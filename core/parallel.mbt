///|
/// Longest-path level of one step: 0 when it has no known parent, otherwise
/// 1 + max(level(parent)). Parents missing from `levels` are ignored
/// defensively (topological order guarantees known parents come first).
fn step_parallel_level(
  step_id : String,
  rev : Map[String, Array[String]],
  levels : Map[String, Int32],
) -> Int32 {
  let mut level = 0
  match rev.get(step_id) {
    Some(parents) =>
      for parent in parents {
        match levels.get(parent) {
          Some(parent_level) =>
            if parent_level + 1 > level {
              level = parent_level + 1
            }
          None => ()
        }
      }
    None => ()
  }
  level
}

///|
/// Compute deterministic parallel groups (topological levels) from a
/// topological order and the reverse adjacency (parents) map. Group order is
/// the level number; within a group steps keep their topological relative
/// order. Groups are disjoint and cover every id in `topo`.
fn compute_parallel_groups(
  topo : Array[String],
  rev : Map[String, Array[String]],
) -> Array[Array[String]] {
  let levels : Map[String, Int32] = Map([])
  let groups : Array[Array[String]] = []
  for id in topo {
    let level = step_parallel_level(id, rev, levels)
    levels.set(id, level)
    while groups.length() <= level {
      groups.push([])
    }
    groups[level].push(id)
  }
  groups
}
