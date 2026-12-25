///|
test "generated script path helpers normalize trailing separators" {
  assert_eq(generated_scripts_dir("data"), "data/generated")
  assert_eq(generated_scripts_dir("data/"), "data/generated")
  assert_eq(generated_scripts_dir("data\\"), "data/generated")
  assert_eq(generated_scripts_dir("\\data\\ops\\"), "/data/ops/generated")
  assert_eq(generated_scripts_dir("/"), "/generated")
  assert_eq(generated_scripts_dir("  data  "), "data/generated")
  assert_eq(generated_scripts_dir(""), "generated")
  assert_eq(generated_scripts_dir("   "), "generated")
  assert_eq(generated_script_path("data", "op.py"), "data/generated/op.py")
  assert_eq(generated_script_path("data/", "op.py"), "data/generated/op.py")
  assert_eq(generated_script_path("", "op.py"), "generated/op.py")
}

///|
async test "save_generated_script writes then is idempotent and conflicts" {
  with_temp_data_dir(async fn(dir) {
    let first = match save_generated_script(dir, "gen.demo.py", "print(1)\n") {
      Ok(path) => path
      Err(error) => abort("save failed: \{error.message}")
    }
    assert_eq(first, generated_script_path(dir, "gen.demo.py"))
    assert_true(@fs.exists(first))
    assert_eq(@fs.read_text(first), "print(1)\n")
    // Saving identical content again succeeds and keeps the file unchanged.
    match save_generated_script(dir, "gen.demo.py", "print(1)\n") {
      Ok(path) => assert_eq(path, first)
      Err(error) => abort("idempotent save failed: \{error.message}")
    }
    assert_eq(@fs.read_text(first), "print(1)\n")
    // Different content under the same script name is a conflict.
    let conflict = match
      save_generated_script(dir, "gen.demo.py", "print(2)\n") {
      Err(error) => error
      Ok(_) => abort("expected conflict error")
    }
    assert_eq(conflict.code, @shared.ErrorCode::Conflict)
    assert_eq(@fs.read_text(first), "print(1)\n")
  })
}

///|
async test "save_generated_script reports mkdir failure as internal error" {
  with_temp_data_dir(async fn(dir) {
    // Occupy `<data_dir>/generated` with a regular file so mkdir fails.
    @fs.write_text(generated_scripts_dir(dir), "blocker") catch {
      error => abort("setup failed: \{error}")
    }
    let failure = match
      save_generated_script(dir, "gen.demo.py", "print(1)\n") {
      Err(error) => error
      Ok(_) => abort("expected internal error")
    }
    assert_eq(failure.code, @shared.ErrorCode::InternalError)
  })
}
