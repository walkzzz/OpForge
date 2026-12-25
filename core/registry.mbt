///|
/// Storage abstraction for operator descriptors, injected into registry
/// service functions so core stays pure and tests can use in-memory storage.
pub(open) trait OperatorStore {
  fn list(Self) -> Array[@shared.OperatorDescriptor]
  fn get(Self, String, String) -> @shared.OperatorDescriptor?
  fn put(Self, @shared.OperatorDescriptor) -> Unit
  fn remove(Self, String, String) -> Unit
}

///|
/// In-memory operator store used by tests and simple callers.
pub struct MemoryOperatorStore {
  operators : Array[@shared.OperatorDescriptor]
}

///|
pub fn MemoryOperatorStore::new() -> MemoryOperatorStore {
  { operators: [], }
}

///|
pub fn MemoryOperatorStore::from_operators(
  operators : Array[@shared.OperatorDescriptor],
) -> MemoryOperatorStore {
  { operators: operators.copy(), }
}

///|
pub impl OperatorStore for MemoryOperatorStore with fn list(
  self : MemoryOperatorStore,
) -> Array[@shared.OperatorDescriptor] {
  self.operators.copy()
}

///|
pub impl OperatorStore for MemoryOperatorStore with fn get(
  self : MemoryOperatorStore,
  id : String,
  version : String,
) -> @shared.OperatorDescriptor? {
  for item in self.operators {
    if item.id == id && item.version == version {
      return Some(item)
    }
  }
  None
}

///|
pub impl OperatorStore for MemoryOperatorStore with fn put(
  self : MemoryOperatorStore,
  descriptor : @shared.OperatorDescriptor,
) -> Unit {
  for index = 0; index < self.operators.length(); index = index + 1 {
    let item = self.operators[index]
    if item.id == descriptor.id && item.version == descriptor.version {
      self.operators[index] = descriptor
      return
    }
  }
  self.operators.push(descriptor)
}

///|
pub impl OperatorStore for MemoryOperatorStore with fn remove(
  self : MemoryOperatorStore,
  id : String,
  version : String,
) -> Unit {
  for index = 0; index < self.operators.length(); index = index + 1 {
    let item = self.operators[index]
    if item.id == id && item.version == version {
      ignore(self.operators.remove(index))
      return
    }
  }
}

///|
/// Registry query filter with pagination.
#derive(Eq, Debug)
pub(all) struct OperatorFilter {
  category : String?
  modality : String?
  tag : String?
  status : @shared.OperatorStatus?
  keyword : String?
  page : Int32
  page_size : Int32
}

///|
pub fn OperatorFilter::new() -> OperatorFilter {
  {
    category: None,
    modality: None,
    tag: None,
    status: None,
    keyword: None,
    page: 1,
    page_size: 20,
  }
}

///|
fn validation_error(message : String) -> @shared.OpforgeError {
  @shared.OpforgeError::validation(message)
}

///|
fn not_found_error(message : String) -> @shared.OpforgeError {
  @shared.OpforgeError::not_found(message)
}

///|
fn conflict_error(message : String) -> @shared.OpforgeError {
  @shared.OpforgeError::conflict(message)
}

///|
fn validate_non_empty(
  field_name : String,
  value : String,
) -> Result[Unit, @shared.OpforgeError] {
  if value.trim().is_empty() {
    Err(validation_error("\{field_name} must not be empty"))
  } else {
    Ok(())
  }
}

///|
fn validate_param_definition(
  param : @shared.ParamSpec,
) -> Result[Unit, @shared.OpforgeError] {
  if param.name.trim().is_empty() {
    return Err(validation_error("parameter name must not be empty"))
  }
  match param.param_type {
    @shared.ParamType::Enum(values) =>
      if values.length() == 0 {
        return Err(
          validation_error(
            "parameter '\{param.name}' enum values must not be empty",
          ),
        )
      }
    _ => ()
  }
  match (param.min_value, param.max_value) {
    (Some(min), Some(max)) =>
      if min > max {
        return Err(
          validation_error(
            "parameter '\{param.name}' min_value must not exceed max_value",
          ),
        )
      }
    _ => ()
  }
  Ok(())
}

///|
fn validate_param_specs(
  params : Array[@shared.ParamSpec],
) -> Result[Unit, @shared.OpforgeError] {
  let names : Array[String] = []
  for param in params {
    match validate_param_definition(param) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    if names.contains(param.name) {
      return Err(validation_error("duplicate parameter name '\{param.name}'"))
    }
    names.push(param.name)
  }
  Ok(())
}

///|
/// Validate an operator descriptor before it enters the registry.
pub fn validate_descriptor(
  descriptor : @shared.OperatorDescriptor,
) -> Result[Unit, @shared.OpforgeError] {
  match validate_non_empty("schema_version", descriptor.schema_version) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  match validate_non_empty("id", descriptor.id) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  match validate_non_empty("name", descriptor.name) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  match validate_non_empty("version", descriptor.version) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  validate_param_specs(descriptor.params)
}

///|
fn parse_version_parts(version : String) -> Array[Int32]? {
  let parts = version.split(".").collect()
  let numbers : Array[Int32] = []
  for part in parts {
    if part.is_empty() {
      return None
    }
    let number : Int32 = @string.from_str(part.to_owned()) catch {
      _ => return None
    }
    numbers.push(number)
  }
  Some(numbers)
}

///|
fn compare_lexicographic(a : String, b : String) -> Int32 {
  let a_len = a.length()
  let b_len = b.length()
  let limit = if a_len < b_len { a_len } else { b_len }
  for index = 0; index < limit; index = index + 1 {
    let left = a[index]
    let right = b[index]
    if left < right {
      return -1
    }
    if left > right {
      return 1
    }
  }
  if a_len < b_len {
    -1
  } else if a_len > b_len {
    1
  } else {
    0
  }
}

///|
/// Compare dotted numeric versions; non-numeric versions fall back to
/// lexicographic string comparison. Missing numeric segments are treated as
/// zero.
pub fn compare_versions(a : String, b : String) -> Int32 {
  match (parse_version_parts(a), parse_version_parts(b)) {
    (Some(xs), Some(ys)) => {
      let max_len = if xs.length() > ys.length() {
        xs.length()
      } else {
        ys.length()
      }
      for index = 0; index < max_len; index = index + 1 {
        let x = if index < xs.length() { xs[index] } else { 0 }
        let y = if index < ys.length() { ys[index] } else { 0 }
        if x < y {
          return -1
        }
        if x > y {
          return 1
        }
      }
      0
    }
    _ => compare_lexicographic(a, b)
  }
}

///|
fn latest_active_descriptor(
  descriptors : Array[@shared.OperatorDescriptor],
  id : String,
) -> @shared.OperatorDescriptor? {
  let mut best : @shared.OperatorDescriptor? = None
  for item in descriptors {
    if item.id == id && item.status == @shared.OperatorStatus::Active {
      match best {
        None => best = Some(item)
        Some(current) =>
          if compare_versions(item.version, current.version) > 0 {
            best = Some(item)
          }
      }
    }
  }
  best
}

///|
fn descriptor_contains_keyword(
  descriptor : @shared.OperatorDescriptor,
  keyword : String,
) -> Bool {
  if descriptor.id.contains(keyword) ||
    descriptor.name.contains(keyword) ||
    descriptor.description.contains(keyword) {
    return true
  }
  for tag in descriptor.tags {
    if tag.contains(keyword) {
      return true
    }
  }
  false
}

///|
fn matches_filter(
  descriptor : @shared.OperatorDescriptor,
  filter : OperatorFilter,
) -> Bool {
  match filter.category {
    Some(category) => if descriptor.category != category { return false }
    None => ()
  }
  match filter.modality {
    Some(modality) =>
      if !descriptor.modalities.contains(modality) {
        return false
      }
    None => ()
  }
  match filter.tag {
    Some(tag) => if !descriptor.tags.contains(tag) { return false }
    None => ()
  }
  match filter.status {
    Some(status) => if descriptor.status != status { return false }
    None => ()
  }
  match filter.keyword {
    Some(keyword) =>
      if !descriptor_contains_keyword(descriptor, keyword) {
        return false
      }
    None => ()
  }
  true
}

///|
fn[T : OperatorStore] deprecate_other_active_versions(
  store : T,
  id : String,
  keep_version : String,
) -> Unit {
  for item in store.list() {
    if item.id == id &&
      item.version != keep_version &&
      item.status == @shared.OperatorStatus::Active {
      store.put({ ..item, status: @shared.OperatorStatus::Deprecated, })
    }
  }
}

///|
fn validate_pagination(
  filter : OperatorFilter,
) -> Result[Unit, @shared.OpforgeError] {
  if filter.page < 1 {
    return Err(validation_error("page must be >= 1"))
  }
  if filter.page_size < 1 || filter.page_size > 100 {
    return Err(validation_error("page_size must be between 1 and 100"))
  }
  Ok(())
}

///|
/// Register a new operator version. Rejects invalid descriptors and duplicate
/// id+version; registering an active version deprecates other active versions
/// of the same operator id.
pub fn[T : OperatorStore] register_operator(
  store : T,
  descriptor : @shared.OperatorDescriptor,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match validate_descriptor(descriptor) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  match store.get(descriptor.id, descriptor.version) {
    Some(_) =>
      Err(
        conflict_error(
          "operator '\{descriptor.id}' version '\{descriptor.version}' already exists",
        ),
      )
    None => {
      if descriptor.status == @shared.OperatorStatus::Active {
        deprecate_other_active_versions(
          store,
          descriptor.id,
          descriptor.version,
        )
      }
      store.put(descriptor)
      Ok(descriptor)
    }
  }
}

///|
/// Register several operator descriptors atomically. Every descriptor is
/// validated and checked for batch-internal and store conflicts before any
/// write happens, so a failing batch leaves the store untouched. Active
/// registrations deprecate other active versions of the same operator id
/// (the last active version in the batch wins). Returns the store's final
/// state for each requested id+version.
pub fn[T : OperatorStore] register_operators(
  store : T,
  descriptors : Array[@shared.OperatorDescriptor],
) -> Result[Array[@shared.OperatorDescriptor], @shared.OpforgeError] {
  if descriptors.is_empty() {
    return Err(validation_error("operators must not be empty"))
  }
  let batch_keys : Array[String] = []
  for descriptor in descriptors {
    match validate_descriptor(descriptor) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
    let key = "\{descriptor.id}@\{descriptor.version}"
    if batch_keys.contains(key) {
      return Err(
        validation_error(
          "duplicate operator '\{descriptor.id}' version '\{descriptor.version}' in batch",
        ),
      )
    }
    batch_keys.push(key)
    match store.get(descriptor.id, descriptor.version) {
      Some(_) =>
        return Err(
          conflict_error(
            "operator '\{descriptor.id}' version '\{descriptor.version}' already exists",
          ),
        )
      None => ()
    }
  }
  // Commit phase: the pre-flight checks above guarantee every
  // `register_operator` call succeeds, so a failure cannot leave a partial
  // write behind.
  for descriptor in descriptors {
    match register_operator(store, descriptor) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
  }
  let registered : Array[@shared.OperatorDescriptor] = []
  let final_state = store.list()
  for descriptor in descriptors {
    for item in final_state {
      if item.id == descriptor.id && item.version == descriptor.version {
        registered.push(item)
      }
    }
  }
  Ok(registered)
}

///|
/// Get a specific operator version, or the highest active version when
/// version is None.
pub fn[T : OperatorStore] get_operator(
  store : T,
  id : String,
  version : String?,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match version {
    Some(exact) =>
      match store.get(id, exact) {
        Some(descriptor) => Ok(descriptor)
        None =>
          Err(not_found_error("operator '\{id}' version '\{exact}' not found"))
      }
    None =>
      match latest_active_descriptor(store.list(), id) {
        Some(descriptor) => Ok(descriptor)
        None => Err(not_found_error("no active version for operator '\{id}'"))
      }
  }
}

///|
/// List operators with filtering, stable sorting and pagination.
/// Ordered by id ascending, then semantic version descending.
pub fn[T : OperatorStore] list_operators(
  store : T,
  filter : OperatorFilter,
) -> Result[@shared.OperatorListResult, @shared.OpforgeError] {
  match validate_pagination(filter) {
    Err(error) => return Err(error)
    Ok(_) => ()
  }
  let matched : Array[@shared.OperatorDescriptor] = []
  for descriptor in store.list() {
    if matches_filter(descriptor, filter) {
      matched.push(descriptor)
    }
  }
  matched.sort_by((a, b) => {
    let by_id = compare_lexicographic(a.id, b.id)
    if by_id != 0 {
      by_id
    } else {
      -compare_versions(a.version, b.version)
    }
  })
  let total = matched.length()
  let start = (filter.page - 1) * filter.page_size
  let items : Array[@shared.OperatorDescriptor] = if start >= total {
    []
  } else {
    let end = if start + filter.page_size > total {
      total
    } else {
      start + filter.page_size
    }
    matched[start:end].to_owned()
  }
  Ok(
    @shared.OperatorListResult::new(items, total, filter.page, filter.page_size),
  )
}

///|
/// Update a draft operator version. Only draft versions can be modified and
/// id/version cannot be changed.
pub fn[T : OperatorStore] update_operator(
  store : T,
  id : String,
  version : String,
  updated : @shared.OperatorDescriptor,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match store.get(id, version) {
    None =>
      Err(not_found_error("operator '\{id}' version '\{version}' not found"))
    Some(existing) =>
      if existing.status != @shared.OperatorStatus::Draft {
        return Err(
          conflict_error("only draft operator versions can be updated"),
        )
      } else {
        match validate_descriptor(updated) {
          Err(error) => Err(error)
          Ok(_) =>
            if updated.id != id || updated.version != version {
              Err(
                validation_error(
                  "id and version must match the target resource",
                ),
              )
            } else {
              let next = { ..updated, created_at: existing.created_at, }
              store.put(next)
              Ok(next)
            }
        }
      }
  }
}

///|
/// Activate a draft operator version (draft -> active). Other active versions
/// of the same id are deprecated to keep active version unique.
pub fn[T : OperatorStore] activate_operator(
  store : T,
  id : String,
  version : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match store.get(id, version) {
    None =>
      Err(not_found_error("operator '\{id}' version '\{version}' not found"))
    Some(descriptor) =>
      match descriptor.status {
        @shared.OperatorStatus::Draft => {
          deprecate_other_active_versions(store, id, version)
          let next = { ..descriptor, status: @shared.OperatorStatus::Active, }
          store.put(next)
          Ok(next)
        }
        @shared.OperatorStatus::Active =>
          Err(conflict_error("operator version is already active"))
        @shared.OperatorStatus::Deprecated =>
          Err(conflict_error("deprecated operator version cannot be activated"))
      }
  }
}

///|
/// Deprecate an active operator version (active -> deprecated).
pub fn[T : OperatorStore] deprecate_operator(
  store : T,
  id : String,
  version : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match store.get(id, version) {
    None =>
      Err(not_found_error("operator '\{id}' version '\{version}' not found"))
    Some(descriptor) =>
      match descriptor.status {
        @shared.OperatorStatus::Active => {
          let next = {
            ..descriptor,
            status: @shared.OperatorStatus::Deprecated,
          }
          store.put(next)
          Ok(next)
        }
        @shared.OperatorStatus::Draft =>
          Err(conflict_error("only active operator versions can be deprecated"))
        @shared.OperatorStatus::Deprecated =>
          Err(conflict_error("operator version is already deprecated"))
      }
  }
}

///|
/// Physically delete a draft operator version. Non-draft versions return
/// Conflict.
pub fn[T : OperatorStore] delete_operator(
  store : T,
  id : String,
  version : String,
) -> Result[@shared.OperatorDescriptor, @shared.OpforgeError] {
  match store.get(id, version) {
    None =>
      Err(not_found_error("operator '\{id}' version '\{version}' not found"))
    Some(descriptor) =>
      if descriptor.status != @shared.OperatorStatus::Draft {
        Err(conflict_error("only draft operator versions can be deleted"))
      } else {
        store.remove(id, version)
        Ok(descriptor)
      }
  }
}
