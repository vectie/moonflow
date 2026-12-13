///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Node {
  work_item_id : String
  product_id : String
  operation : String
  depends_on : Array[String]
  layer : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Report {
  contract_id : String
  graph_id : String
  source_graph_digest : String
  nodes : Array[Node]
  layers : Array[Array[String]]
  root_item_ids : Array[String]
  leaf_item_ids : Array[String]
  edge_count : Int32
}

///|
#derive(FromJson, ToJson, Eq)
pub(all) struct Edit {
  work_item_id : String
  input_artifacts : Array[String]
  depends_on : Array[String]
  acceptance_criteria : Array[String]
  timeout_ms : Int32
}

///|
pub(all) struct Graph {
  nodes : Array[Node]
  ids : Map[String, Int32]
  prerequisites : Array[Array[Int32]]
  consumers : Array[Array[Int32]]
}

///|
pub fn graph(nodes : Array[Node]) -> Graph raise {
  let ids = Map([])
  guard nodes.length() > 0 && nodes.length() <= 256 else {
    fail("expected 1..256 declarations")
  }
  for i, node in nodes {
    guard !ids.contains(node.work_item_id) else { fail("Duplicate work item.") }
    ids[node.work_item_id] = i
  }
  let consumers = Array::makei(nodes.length(), _ => [])
  let prerequisites = []
  for i, node in nodes {
    let deps = []
    for key in node.depends_on {
      guard ids.get(key) is Some(parent) else { fail("Unknown prerequisite.") }
      guard parent != i else { fail("An item cannot require itself.") }
      guard !deps.contains(parent) else { fail("Duplicate prerequisite.") }
      deps.push(parent)
      consumers[parent].push(i)
    }
    prerequisites.push(deps)
  }
  { nodes, ids, prerequisites, consumers, }
}

///|
// Use source order inside each frontier, even when declarations are listed in
// reverse dependency order. Each edge contributes to the depth exactly once.
pub fn Graph::report(self : Graph, base : Report) -> Report raise {
  let degree = self.prerequisites.map(a => a.length())
  let depths = Array::make(self.nodes.length(), 0)
  let layers = []
  let ids = self.nodes.map(n => n.work_item_id)
  let roots = []
  let leaves = []
  let mut edges = 0
  let mut frontier = []
  for i, node in self.nodes {
    if degree[i] == 0 {
      frontier.push(i)
      roots.push(node.work_item_id)
    }
    if self.consumers[i].is_empty() {
      leaves.push(node.work_item_id)
    }
    edges += degree[i]
  }
  while !frontier.is_empty() {
    let next = []
    for i in frontier {
      depths[i] = layers.length()
      for j in self.consumers[i] {
        degree[j] -= 1
        if degree[j] == 0 {
          next.push(j)
        }
      }
    }
    layers.push(frontier.map(i => ids[i]))
    next.sort()
    frontier = next
  }
  guard degree.all(n => n == 0) else {
    fail(
      "These prerequisites create a dependency cycle. Remove a link or cancel.",
    )
  }
  let nodes = Array::makei(ids.length(), i => Node::{
    ..self.nodes[i],
    layer: depths[i],
  })
  {
    ..base,
    nodes,
    layers,
    root_item_ids: roots,
    leaf_item_ids: leaves,
    edge_count: edges,
  }
}

///|
pub fn Graph::closure(
  self : Graph,
  index : Int32,
  downstream~ : Bool = false,
) -> Array[Int32] {
  let direction = if downstream { self.consumers } else { self.prerequisites }
  let queue = direction[index].copy()
  let seen = Set([])
  while queue.pop() is Some(current) {
    if seen.contains(current) {
      continue
    }
    seen.insert(current)
    for i in direction[current] {
      queue.push(i)
    }
  }
  let result = []
  for i, _ in self.nodes {
    if seen.contains(i) {
      result.push(i)
    }
  }
  result
}

///|
pub fn safe_id(name : String) -> Bool {
  !name.is_empty() &&
  name.length() <= 128 &&
  name != "." &&
  !name.contains("..") &&
  name
  .iter()
  .all(c => c is ('0'..<='9' | 'a'..<='z' | 'A'..<='Z' | '_' | '.' | '-'))
}

///|
pub fn valid_path(s : String) -> Bool {
  let path = s.trim().to_owned().replace_all(old="\\", new="/")
  path.split("/").all(p => p != "" && p != "..")
}
