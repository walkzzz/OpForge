///|
/// A single registered schema migration step: transforms a decoded JSON
/// snapshot from `from_version` to `to_version`. The final step of a chain
/// must set `schema_version` to the target version; `apply_migrations`
/// enforces this so a chain can never silently leave stale data.
pub(all) struct SchemaMigration {
  from_version : String
  to_version : String
  migrate : (@json.Json) -> Result[@json.Json, @shared.OpforgeError]
}

///|
/// Apply a chain of registered migrations to bring `json` from
/// `from_version` to `to_version`. The shortest path is found by BFS in
/// registration order (deterministic); cycles are safe (visited set).
/// Identity (`from_version == to_version`) returns the input unchanged.
/// Errors are explicit: no path, a failing step, or a chain whose result
/// does not carry `schema_version == to_version` all return `Err` — never
/// silent corruption.
pub fn apply_migrations(
  json : @json.Json,
  from_version : String,
  to_version : String,
  migrations : Array[SchemaMigration],
) -> Result[@json.Json, @shared.OpforgeError] {
  if from_version == to_version {
    return Ok(json)
  }
  let queue : Array[(String, Array[Int32])] = [(from_version, [])]
  let visited : Array[String] = [from_version]
  let mut head = 0
  let mut path : Array[Int32]? = None
  while head < queue.length() && path is None {
    let (version, steps) = queue[head]
    head += 1
    for index = 0; index < migrations.length(); index = index + 1 {
      let migration = migrations[index]
      if migration.from_version == version &&
        !visited.contains(migration.to_version) {
        let next_steps = steps.copy()
        next_steps.push(index)
        if migration.to_version == to_version {
          path = Some(next_steps)
          break
        }
        visited.push(migration.to_version)
        queue.push((migration.to_version, next_steps))
      }
    }
  }
  let steps = match path {
    None =>
      return Err(
        @shared.OpforgeError::internal(
          "no migration path from schema_version '\{from_version}' to '\{to_version}'",
        ),
      )
    Some(steps) => steps
  }
  let mut current = json
  for index in steps {
    let migration = migrations[index]
    current = match (migration.migrate)(current) {
      Err(error) =>
        return Err(
          @shared.OpforgeError::internal(
            "migration \{migration.from_version} -> \{migration.to_version} failed: \{error.message}",
          ),
        )
      Ok(migrated) => migrated
    }
  }
  match current {
    { "schema_version": String(version), .. } =>
      if version == to_version {
        Ok(current)
      } else {
        Err(
          @shared.OpforgeError::internal(
            "migration chain produced schema_version '\{version}', expected '\{to_version}'",
          ),
        )
      }
    _ =>
      Err(
        @shared.OpforgeError::internal(
          "migration chain result has no schema_version string",
        ),
      )
  }
}
