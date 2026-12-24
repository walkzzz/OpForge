///|
test "WorkerDescriptor::new provides safe defaults" {
  let worker = @shared.WorkerDescriptor::new("local-1", "Local worker")
  assert_eq(worker.schema_version, @shared.SCHEMA_VERSION)
  assert_eq(worker.id, "local-1")
  assert_eq(worker.name, "Local worker")
  assert_eq(worker.kind, @shared.WorkerKind::LocalProcess)
  assert_eq(worker.capabilities, @shared.Capabilities::new(true, false))
  assert_eq(worker.max_parallel_steps, 1)
  assert_eq(worker.heartbeat_timeout_ms, 30000)
  assert_eq(worker.status, @shared.WorkerStatus::Active)
  assert_eq(worker.registered_at, 0L)
  assert_eq(worker.last_heartbeat_at, 0L)
}

///|
test "WorkerDescriptor JSON roundtrip" {
  let worker : @shared.WorkerDescriptor = {
    ..@shared.WorkerDescriptor::new("local-1", "Local worker"),
    max_parallel_steps: 4,
    heartbeat_timeout_ms: 5000,
    status: @shared.WorkerStatus::Offline,
    registered_at: 1700000000000L,
    last_heartbeat_at: 1700000001000L,
  }
  let parsed : @shared.WorkerDescriptor = @json.from_json(
    @json.parse(worker.to_json().stringify()),
  )
  assert_eq(parsed, worker)
}

///|
test "WorkerDescriptor rejects missing fields and invalid enums" {
  let missing : @shared.WorkerDescriptor? = Some(
    @json.from_json(@json.parse("{\"id\":\"x\"}")),
  ) catch {
    _ => None
  }
  assert_eq(missing, None)
  let full = @shared.WorkerDescriptor::new("x", "X").to_json()
  let bad_kind : Json = @json.parse(
    full.stringify().replace_all(old="\"LocalProcess\"", new="\"Remote\""),
  )
  let parsed_bad : @shared.WorkerDescriptor? = Some(@json.from_json(bad_kind)) catch {
    _ => None
  }
  assert_eq(parsed_bad, None)
  let bad_status : Json = @json.parse(
    full.stringify().replace_all(old="\"Active\"", new="\"Dead\""),
  )
  let parsed_status : @shared.WorkerDescriptor? = Some(
    @json.from_json(bad_status),
  ) catch {
    _ => None
  }
  assert_eq(parsed_status, None)
}

///|
test "WorkerSnapshot JSON roundtrip and missing workers rejected" {
  let worker = @shared.WorkerDescriptor::new("local-1", "Local worker")
  let snapshot = @shared.WorkerSnapshot::new([worker])
  let parsed : @shared.WorkerSnapshot = @json.from_json(
    @json.parse(snapshot.to_json().stringify()),
  )
  assert_eq(parsed, snapshot)
  assert_eq(parsed.schema_version, @shared.SCHEMA_VERSION)
  let bad : @shared.WorkerSnapshot? = Some(
    @json.from_json(@json.parse("{\"schema_version\":\"1.0\"}")),
  ) catch {
    _ => None
  }
  assert_eq(bad, None)
}
