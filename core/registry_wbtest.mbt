///|
fn make_descriptor(
  id : String,
  version : String,
  status : @shared.OperatorStatus,
) -> @shared.OperatorDescriptor {
  let descriptor = @shared.OperatorDescriptor::new(
    id,
    "Operator " + id,
    version,
  )
  {
    ..descriptor,
    category: "text",
    modalities: ["text"],
    description: "desc for " + id,
    tags: ["tag1"],
    params: [
      @shared.ParamSpec::new(
        "text",
        @shared.ParamType::String,
        true,
        "input text",
      ),
    ],
    status,
  }
}

///|
fn[T] expect_ok(result : Result[T, @shared.OpforgeError]) -> T {
  match result {
    Ok(value) => value
    Err(error) => abort("expected Ok but got error: \{error.message}")
  }
}

///|
fn[T] expect_err(
  result : Result[T, @shared.OpforgeError],
) -> @shared.OpforgeError {
  match result {
    Ok(_) => abort("expected Err but got Ok")
    Err(error) => error
  }
}

///|
fn must_get_operator(
  store : MemoryOperatorStore,
  id : String,
  version : String,
) -> @shared.OperatorDescriptor {
  match OperatorStore::get(store, id, version) {
    Some(descriptor) => descriptor
    None => abort("operator \{id} version \{version} not found")
  }
}

///|
test "register, get and duplicate conflict" {
  let store = MemoryOperatorStore::new()
  let draft = make_descriptor(
    "text.length",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  let registered = expect_ok(register_operator(store, draft))
  assert_eq(registered.id, "text.length")
  assert_eq(expect_ok(get_operator(store, "text.length", Some("1.0.0"))), draft)
  // No active version yet.
  let no_active = expect_err(get_operator(store, "text.length", None))
  assert_eq(no_active.code, @shared.ErrorCode::NotFound)
  // Duplicate id+version returns conflict.
  let duplicate = expect_err(register_operator(store, draft))
  assert_eq(duplicate.code, @shared.ErrorCode::Conflict)
  // Another version of the same operator is independent.
  let second = make_descriptor(
    "text.length",
    "2.0.0",
    @shared.OperatorStatus::Draft,
  )
  ignore(expect_ok(register_operator(store, second)))
  assert_eq(
    expect_ok(get_operator(store, "text.length", Some("2.0.0"))).version,
    "2.0.0",
  )
  assert_eq(must_get_operator(store, "text.length", "1.0.0").version, "1.0.0")
}

///|
test "lifecycle activation deprecates previous active version" {
  let store = MemoryOperatorStore::new()
  let v1 = make_descriptor(
    "text.length",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  let v2 = make_descriptor(
    "text.length",
    "2.0.0",
    @shared.OperatorStatus::Draft,
  )
  ignore(expect_ok(register_operator(store, v1)))
  ignore(expect_ok(register_operator(store, v2)))
  let active_v1 = expect_ok(activate_operator(store, "text.length", "1.0.0"))
  assert_eq(active_v1.status, @shared.OperatorStatus::Active)
  assert_eq(
    expect_ok(get_operator(store, "text.length", None)).version,
    "1.0.0",
  )
  // Activating v2 automatically deprecates v1.
  let active_v2 = expect_ok(activate_operator(store, "text.length", "2.0.0"))
  assert_eq(active_v2.status, @shared.OperatorStatus::Active)
  assert_eq(
    must_get_operator(store, "text.length", "1.0.0").status,
    @shared.OperatorStatus::Deprecated,
  )
  assert_eq(
    expect_ok(get_operator(store, "text.length", None)).version,
    "2.0.0",
  )
  // Illegal transitions.
  assert_eq(
    expect_err(activate_operator(store, "text.length", "2.0.0")).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    expect_err(activate_operator(store, "text.length", "1.0.0")).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    expect_err(deprecate_operator(store, "text.length", "1.0.0")).code,
    @shared.ErrorCode::Conflict,
  )
  let deprecated = expect_ok(deprecate_operator(store, "text.length", "2.0.0"))
  assert_eq(deprecated.status, @shared.OperatorStatus::Deprecated)
  assert_eq(
    expect_err(get_operator(store, "text.length", None)).code,
    @shared.ErrorCode::NotFound,
  )
}

///|
test "update only draft and preserve created_at" {
  let store = MemoryOperatorStore::new()
  let draft = {
    ..make_descriptor("text.length", "1.0.0", @shared.OperatorStatus::Draft),
    created_at: 100L,
    updated_at: 100L,
  }
  ignore(expect_ok(register_operator(store, draft)))
  let updated_input = {
    ..draft,
    description: "updated description",
    created_at: 999L,
    updated_at: 200L,
  }
  let updated = expect_ok(
    update_operator(store, "text.length", "1.0.0", updated_input),
  )
  assert_eq(updated.description, "updated description")
  assert_eq(updated.created_at, 100L)
  assert_eq(updated.updated_at, 200L)
  // Changing id/version in body is rejected.
  let changed_id = { ..updated_input, id: "other.id", }
  assert_eq(
    expect_err(update_operator(store, "text.length", "1.0.0", changed_id)).code,
    @shared.ErrorCode::ValidationError,
  )
  // Non-draft cannot be updated.
  ignore(expect_ok(activate_operator(store, "text.length", "1.0.0")))
  assert_eq(
    expect_err(update_operator(store, "text.length", "1.0.0", updated_input)).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    expect_err(update_operator(store, "missing", "1.0.0", updated_input)).code,
    @shared.ErrorCode::NotFound,
  )
}

///|
test "delete only draft" {
  let store = MemoryOperatorStore::new()
  let draft = make_descriptor("tmp.op", "1.0.0", @shared.OperatorStatus::Draft)
  ignore(expect_ok(register_operator(store, draft)))
  let deleted = expect_ok(delete_operator(store, "tmp.op", "1.0.0"))
  assert_eq(deleted.id, "tmp.op")
  assert_eq(
    expect_err(get_operator(store, "tmp.op", Some("1.0.0"))).code,
    @shared.ErrorCode::NotFound,
  )
  // Active version cannot be deleted.
  let active = make_descriptor(
    "keep.op",
    "1.0.0",
    @shared.OperatorStatus::Active,
  )
  ignore(expect_ok(register_operator(store, active)))
  assert_eq(
    expect_err(delete_operator(store, "keep.op", "1.0.0")).code,
    @shared.ErrorCode::Conflict,
  )
  assert_eq(
    expect_err(delete_operator(store, "missing.op", "1.0.0")).code,
    @shared.ErrorCode::NotFound,
  )
}

///|
test "descriptor validation rejects invalid definitions" {
  let store = MemoryOperatorStore::new()
  let empty_id = {
    ..make_descriptor("", "1.0.0", @shared.OperatorStatus::Draft),
  }
  assert_eq(
    expect_err(register_operator(store, empty_id)).code,
    @shared.ErrorCode::ValidationError,
  )
  let empty_name = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    name: "   ",
  }
  assert_eq(
    expect_err(register_operator(store, empty_name)).code,
    @shared.ErrorCode::ValidationError,
  )
  let empty_version = make_descriptor("op", "", @shared.OperatorStatus::Draft)
  assert_eq(
    expect_err(register_operator(store, empty_version)).code,
    @shared.ErrorCode::ValidationError,
  )
  let duplicate_params = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    params: [
      @shared.ParamSpec::new("x", @shared.ParamType::String, true, ""),
      @shared.ParamSpec::new("x", @shared.ParamType::Int, false, ""),
    ],
  }
  assert_eq(
    expect_err(register_operator(store, duplicate_params)).code,
    @shared.ErrorCode::ValidationError,
  )
  let bad_enum = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    params: [
      @shared.ParamSpec::new("mode", @shared.ParamType::Enum([]), false, ""),
    ],
  }
  assert_eq(
    expect_err(register_operator(store, bad_enum)).code,
    @shared.ErrorCode::ValidationError,
  )
  let bad_range = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    params: [
      {
        ..@shared.ParamSpec::new("count", @shared.ParamType::Int, false, ""),
        min_value: Some(10.0),
        max_value: Some(1.0),
      },
    ],
  }
  assert_eq(
    expect_err(register_operator(store, bad_range)).code,
    @shared.ErrorCode::ValidationError,
  )
}

///|
test "list filters sorts and paginates stably" {
  let store = MemoryOperatorStore::new()
  let beta_active = {
    ..make_descriptor("beta.op", "1.0.0", @shared.OperatorStatus::Active),
    category: "image",
    modalities: ["image"],
    tags: ["image-tag"],
  }
  let alpha_v1 = make_descriptor(
    "alpha.op",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  let alpha_v2 = make_descriptor(
    "alpha.op",
    "2.0.0",
    @shared.OperatorStatus::Draft,
  )
  ignore(expect_ok(register_operator(store, beta_active)))
  ignore(expect_ok(register_operator(store, alpha_v1)))
  ignore(expect_ok(register_operator(store, alpha_v2)))
  // Default ordering: id ascending, version descending.
  let all = expect_ok(list_operators(store, OperatorFilter::new()))
  assert_eq(all.total, 3)
  assert_eq(all.page, 1)
  assert_eq(all.page_size, 20)
  assert_eq(all.items[0].id, "alpha.op")
  assert_eq(all.items[0].version, "2.0.0")
  assert_eq(all.items[1].version, "1.0.0")
  assert_eq(all.items[2].id, "beta.op")
  // Pagination.
  let page1 = expect_ok(
    list_operators(store, { ..OperatorFilter::new(), page: 1, page_size: 2, }),
  )
  assert_eq(page1.total, 3)
  assert_eq(page1.items.length(), 2)
  let page2 = expect_ok(
    list_operators(store, { ..OperatorFilter::new(), page: 2, page_size: 2, }),
  )
  assert_eq(page2.items.length(), 1)
  assert_eq(page2.items[0].id, "beta.op")
  let page_out = expect_ok(
    list_operators(store, { ..OperatorFilter::new(), page: 5, page_size: 2, }),
  )
  assert_eq(page_out.items.length(), 0)
  assert_eq(page_out.total, 3)
  // Filters.
  assert_eq(
    expect_ok(
      list_operators(store, {
        ..OperatorFilter::new(),
        category: Some("image"),
      }),
    ).total,
    1,
  )
  assert_eq(
    expect_ok(
      list_operators(store, { ..OperatorFilter::new(), modality: Some("text"), }),
    ).total,
    2,
  )
  assert_eq(
    expect_ok(
      list_operators(store, { ..OperatorFilter::new(), tag: Some("image-tag"), }),
    ).total,
    1,
  )
  assert_eq(
    expect_ok(
      list_operators(store, {
        ..OperatorFilter::new(),
        status: Some(@shared.OperatorStatus::Active),
      }),
    ).total,
    1,
  )
  assert_eq(
    expect_ok(
      list_operators(store, { ..OperatorFilter::new(), keyword: Some("alpha"), }),
    ).total,
    2,
  )
  // Invalid pagination.
  assert_eq(
    expect_err(list_operators(store, { ..OperatorFilter::new(), page: 0, })).code,
    @shared.ErrorCode::ValidationError,
  )
  assert_eq(
    expect_err(
      list_operators(store, { ..OperatorFilter::new(), page_size: 101, }),
    ).code,
    @shared.ErrorCode::ValidationError,
  )
}

///|
test "semantic version comparison" {
  assert_true(compare_versions("1.0.0", "1.0.1") < 0)
  assert_true(compare_versions("1.2.0", "1.10.0") < 0)
  assert_true(compare_versions("2.0.0", "1.9.9") > 0)
  assert_eq(compare_versions("1.0", "1.0.0"), 0)
  assert_true(compare_versions("1.0.0", "1.0.0") == 0)
  // Non-numeric fallback compares as strings.
  assert_true(compare_versions("beta", "alpha") > 0)
}

///|
test "version comparison covers empty segment, longer and lexicographic prefix" {
  assert_eq(compare_versions("1.2.3", "1.2"), 1)
  assert_eq(compare_versions("1.2", "1.2.3"), -1)
  assert_eq(compare_versions("1..2", "1.0"), -1)
  assert_eq(compare_versions("v1", "v1.2"), -1)
  assert_eq(compare_versions("v1.2", "v1"), 1)
}

///|
test "get operator without version picks highest active and keyword matches tags" {
  let store = MemoryOperatorStore::new()
  ignore(
    expect_ok(
      register_operator(
        store,
        make_descriptor("op.multi", "1.0.0", @shared.OperatorStatus::Active),
      ),
    ),
  )
  ignore(
    expect_ok(
      register_operator(
        store,
        make_descriptor("op.multi", "2.0.0", @shared.OperatorStatus::Active),
      ),
    ),
  )
  assert_eq(expect_ok(get_operator(store, "op.multi", None)).version, "2.0.0")
  let listed = expect_ok(
    list_operators(store, { ..OperatorFilter::new(), keyword: Some("tag1"), }),
  )
  assert_eq(listed.items.length(), 2)
}

///|
test "memory store removes only the requested version" {
  let store = MemoryOperatorStore::new()
  let keep = make_descriptor("same.id", "2.0.0", @shared.OperatorStatus::Draft)
  let target = make_descriptor(
    "same.id",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  let other = make_descriptor(
    "other.id",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  ignore(expect_ok(register_operator(store, keep)))
  ignore(expect_ok(register_operator(store, target)))
  ignore(expect_ok(register_operator(store, other)))
  let deleted = expect_ok(delete_operator(store, "same.id", "1.0.0"))
  assert_eq(deleted.version, "1.0.0")
  assert_true(OperatorStore::get(store, "same.id", "1.0.0") is None)
  assert_true(OperatorStore::get(store, "same.id", "2.0.0") is Some(_))
  assert_true(OperatorStore::get(store, "other.id", "1.0.0") is Some(_))
  // Removing a missing version leaves existing entries untouched.
  assert_eq(
    expect_err(delete_operator(store, "same.id", "9.9.9")).code,
    @shared.ErrorCode::NotFound,
  )
  assert_true(OperatorStore::get(store, "same.id", "2.0.0") is Some(_))
}

///|
test "descriptor validation rejects empty param name and empty schema_version" {
  let store = MemoryOperatorStore::new()
  let empty_param_name = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    params: [
      @shared.ParamSpec::new("   ", @shared.ParamType::String, false, ""),
    ],
  }
  assert_eq(
    expect_err(register_operator(store, empty_param_name)).code,
    @shared.ErrorCode::ValidationError,
  )
  let empty_schema = {
    ..make_descriptor("op", "1.0.0", @shared.OperatorStatus::Draft),
    schema_version: "",
  }
  assert_eq(
    expect_err(register_operator(store, empty_schema)).code,
    @shared.ErrorCode::ValidationError,
  )
  // from_operators seeds a store from an explicit operator list.
  let seeded = MemoryOperatorStore::from_operators([
    make_descriptor("seed", "1.0.0", @shared.OperatorStatus::Active),
  ])
  assert_eq(must_get_operator(seeded, "seed", "1.0.0").id, "seed")
}

///|
test "registry lifecycle error and highest active version branches" {
  let store = MemoryOperatorStore::new()
  // Two active versions for the same id exercise the version comparison path.
  OperatorStore::put(
    store,
    make_descriptor("op.pick", "1.0.0", @shared.OperatorStatus::Active),
  )
  OperatorStore::put(
    store,
    make_descriptor("op.pick", "1.10.0", @shared.OperatorStatus::Active),
  )
  assert_eq(expect_ok(get_operator(store, "op.pick", None)).version, "1.10.0")
  let draft = make_descriptor(
    "op.draft",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  ignore(expect_ok(register_operator(store, draft)))
  assert_eq(
    expect_err(
      update_operator(store, "op.draft", "1.0.0", { ..draft, name: "   ", }),
    ).code,
    @shared.ErrorCode::ValidationError,
  )
  assert_eq(
    expect_err(activate_operator(store, "missing", "1.0.0")).code,
    @shared.ErrorCode::NotFound,
  )
  assert_eq(
    expect_err(deprecate_operator(store, "missing", "1.0.0")).code,
    @shared.ErrorCode::NotFound,
  )
  assert_eq(
    expect_err(deprecate_operator(store, "op.draft", "1.0.0")).code,
    @shared.ErrorCode::Conflict,
  )
}

///|
test "register_operators rejects empty batch" {
  let store = MemoryOperatorStore::new()
  let error = expect_err(register_operators(store, []))
  assert_eq(error.code, @shared.ErrorCode::ValidationError)
  assert_eq(OperatorStore::list(store).length(), 0)
}

///|
test "register_operators is atomic on invalid descriptor" {
  let store = MemoryOperatorStore::new()
  let good = make_descriptor("gen.ok", "1.0.0", @shared.OperatorStatus::Active)
  let bad = {
    ..make_descriptor("gen.bad", "1.0.0", @shared.OperatorStatus::Active),
    name: "",
  }
  let error = expect_err(register_operators(store, [good, bad]))
  assert_eq(error.code, @shared.ErrorCode::ValidationError)
  assert_eq(OperatorStore::list(store).length(), 0)
  assert_true(OperatorStore::get(store, "gen.ok", "1.0.0") is None)
}

///|
test "register_operators is atomic on duplicate inside batch" {
  let store = MemoryOperatorStore::new()
  let first = make_descriptor(
    "gen.dup",
    "1.0.0",
    @shared.OperatorStatus::Active,
  )
  let second = make_descriptor(
    "gen.dup",
    "1.0.0",
    @shared.OperatorStatus::Draft,
  )
  let error = expect_err(register_operators(store, [first, second]))
  assert_eq(error.code, @shared.ErrorCode::ValidationError)
  assert_eq(OperatorStore::list(store).length(), 0)
}

///|
test "register_operators is atomic on conflict with existing store" {
  let store = MemoryOperatorStore::new()
  ignore(
    expect_ok(
      register_operator(
        store,
        make_descriptor("gen.old", "1.0.0", @shared.OperatorStatus::Active),
      ),
    ),
  )
  let fresh = make_descriptor(
    "gen.new",
    "1.0.0",
    @shared.OperatorStatus::Active,
  )
  let clash = make_descriptor(
    "gen.old",
    "1.0.0",
    @shared.OperatorStatus::Active,
  )
  let error = expect_err(register_operators(store, [fresh, clash]))
  assert_eq(error.code, @shared.ErrorCode::Conflict)
  assert_eq(OperatorStore::list(store).length(), 1)
  assert_true(OperatorStore::get(store, "gen.new", "1.0.0") is None)
}

///|
test "register_operators reports final store state for active versions" {
  let store = MemoryOperatorStore::new()
  let v1 = make_descriptor("gen.multi", "1.0.0", @shared.OperatorStatus::Active)
  let v2 = make_descriptor("gen.multi", "2.0.0", @shared.OperatorStatus::Active)
  let registered = expect_ok(register_operators(store, [v1, v2]))
  assert_eq(registered.length(), 2)
  assert_eq(registered[0].version, "1.0.0")
  assert_eq(registered[0].status, @shared.OperatorStatus::Deprecated)
  assert_eq(registered[1].version, "2.0.0")
  assert_eq(registered[1].status, @shared.OperatorStatus::Active)
  assert_eq(
    must_get_operator(store, "gen.multi", "1.0.0").status,
    @shared.OperatorStatus::Deprecated,
  )
  assert_eq(
    must_get_operator(store, "gen.multi", "2.0.0").status,
    @shared.OperatorStatus::Active,
  )
}

///|
test "register_operators makes every descriptor visible on success" {
  let store = MemoryOperatorStore::new()
  let a = make_descriptor("gen.a", "1.0.0", @shared.OperatorStatus::Active)
  let b = make_descriptor("gen.b", "1.0.0", @shared.OperatorStatus::Active)
  let c = make_descriptor("gen.c", "1.0.0", @shared.OperatorStatus::Draft)
  let registered = expect_ok(register_operators(store, [a, b, c]))
  assert_eq(registered.length(), 3)
  assert_eq(OperatorStore::list(store).length(), 3)
  assert_eq(must_get_operator(store, "gen.a", "1.0.0"), a)
  assert_eq(must_get_operator(store, "gen.b", "1.0.0"), b)
  assert_eq(must_get_operator(store, "gen.c", "1.0.0"), c)
  assert_eq(registered[2].status, @shared.OperatorStatus::Draft)
}
