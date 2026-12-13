///|
fn links(graph : @topology.Graph, ids : Array[Int32]) -> String {
  if ids.is_empty() {
    return "None"
  }
  ids
  .map(i => {
    "<a href=\"#node-\{i}\" data-link=\"\{i}\">" +
    escape_html(graph.nodes[i].work_item_id) +
    "</a>"
  })
  .join(", ")
}

///|
fn editor_panel(info : Json, choices : String) -> String raise {
  if info == Json::null() {
    return ""
  }
  let note = match info {
    { "resume": { "form_sha256": String(digest), .. }, .. } =>
      "<p><strong>Resumed saved plan.</strong> Undo reverses edits from this session. Reset all edits returns to the original source graph. Saved declarations remain editable.</p><p>Saved form SHA-256 <code>" +
      escape_html(digest) +
      "</code></p>"
    _ => ""
  }
  let html =
    $|<section id="authoring" class="selection" hidden aria-label="Edit declared dependencies and timeout">
    $|<h2>Edit prerequisite links and timeouts</h2>
    $|<p>Changes are local to this page until you download a plan form. Dependencies and selected-item timeouts are editable. Input artifact lists and acceptance criteria are also editable. Added or removed steps download as v2; unchanged item sets keep v1 compatibility. The full original source graph travels in the form; no source file, draft, run or approval is changed here.</p>
    $|<p>Source bytes SHA-256: <code>\{escaped(info,"source_bytes_sha256")}</code></p>
    $|<p>Verified native CLI SHA-256: <code>\{escaped(info,"native_cli_sha256")}</code></p>
    $|\{note}
    $|<p id="edit-node">Choose a work item above.</p>
    $|<h3>Add or remove a declared step</h3>
    $|<p>Duplicate an existing declared operation using a new ID. Its owner, operation, schemas, authority and claim stay source-owned; no acceptance is copied. Before removal, explicitly edit any dependent items to remove or replace their prerequisite links. Removal never cascades.</p>
    $|<label>New work item ID<input id="edit-new-id" type="text" maxlength="128"></label>
    $|<button id="edit-duplicate" type="button">Preview duplicate declared operation</button>
    $|<button id="edit-remove-step" type="button">Preview removal of this step</button>
    $|<p id="edit-step-preview" role="status"></p>
    $|<label>Acceptance criteria as a JSON array of distinct nonblank strings<textarea id="edit-criteria-json" rows="6"></textarea></label>
    $|<p>Use JSON escapes for newlines inside a criterion. Exact text and order are preserved. Preview, then Apply to retain the edit; Cancel discards the preview.</p>
    $|<button id="edit-criteria-preview" type="button">Preview acceptance criteria</button>
    $|<p>Pending acceptance criteria:</p><ul id="edit-criteria"></ul>
    $|<label>Prerequisite work item<select id="edit-target"><option value="">Choose a prerequisite</option>\{choices}</select></label>
    $|<button id="edit-add" type="button">Add prerequisite</button>
    $|<button id="edit-remove" type="button">Remove prerequisite</button>
    $|<label>Timeout in milliseconds (1–86400000)<input id="edit-timeout" type="number" min="1" max="86400000" step="1"></label>
    $|<button id="edit-timeout-preview" type="button">Preview timeout</button>
    $|<p id="edit-timeout-pending"></p>
    $|<label>Input artifacts, one workspace-relative path per line<textarea id="edit-inputs" rows="4"></textarea></label>
    $|<button id="edit-inputs-preview" type="button">Preview input artifacts</button>
    $|<p id="edit-inputs-pending"></p>
    $|<p>Pending prerequisites:</p><ul id="edit-pending"></ul>
    $|<button id="edit-apply" type="button">Apply pending changes</button>
    $|<button id="edit-cancel" type="button">Cancel pending changes</button>
    $|<p id="edit-message" role="status" aria-live="polite"></p>
    $|<button id="edit-undo" type="button">Undo last edit</button>
    $|<button id="edit-reset" type="button">Reset all edits</button>
    $|<h3>Changes from the source graph</h3><ul id="edit-changes"></ul>
    $|<button id="edit-download" type="button">Download dependency and timeout plan form</button>
    $|<p>Run the downloaded form through native plan from-form, inspect and prepare with current catalog health. This page validates topology and bounded timeout declarations only; it grants no execution authority. Pending changes must be applied or canceled before download. Closing the page loses unsaved edits.</p>
    $|</section>
  html
}

///|
async fn graph_page(
  report : @topology.Report,
  digest : String,
  author : Json,
) -> String {
  let graph = @topology.graph(report.nodes)
  let products = Map([])
  for node in report.nodes {
    if !products.contains(node.product_id) {
      products[node.product_id] = products.length()
    }
  }
  let panels = StringBuilder()
  for depth, layer in report.layers {
    panels.write_string(
      "<section class=\"layer\" data-layer=\"\{depth}\"><h2>Dependency depth \{depth}</h2><div class=\"cards\">",
    )
    for key in layer {
      let i = graph.ids[key]
      let node = report.nodes[i]
      let html =
        $|<article class="node" id="node-\{i}" data-index="\{i}">
        $|<h3>\{escape_html(key)}</h3><p class="product">\{escape_html(node.product_id)}</p>
        $|<p class="operation">\{escape_html(node.operation)}</p>
        $|<p><strong>Prerequisites:</strong> \{links(graph,graph.prerequisites[i])}</p>
        $|<p><strong>Direct consumers:</strong> \{links(graph,graph.consumers[i])}</p>
        $|<button type="button" data-select="\{i}" hidden>Explore this item</button></article>
      panels.write_string(html)
    }
    panels.write_string("</div></section>")
  }
  let data = ascii(
      json_string({
        "report": Json(report),
        "products": Json(products.keys().collect()),
        "authoring": author,
      }),
    )
    .replace_all(old="<", new="\\u003c")
    .replace_all(old=">", new="\\u003e")
    .replace_all(old="&", new="\\u0026")
  let style = read("scripts/graph_explorer/style.css")
  let script = read("scripts/generated/graph.js")
  guard hash(style) ==
    "sha256:3df33e98a27f87bfda70352294facebfe37c2768758bb1f60d709578e356746c" &&
    hash(script) ==
    "sha256:3327f7ffda628c21b147b6dea88c2b9b0d4417f5f0157b10f4b51df6dc132171" else {
    fail("graph assets differ from reviewed build")
  }
  let identity_help = if author == Json::null() {
    "The renderer checks topology consistency. It cannot authenticate the export or verify current run state. This page opens no files, network services or adapters."
  } else {
    "The pinned native graph-map command read the full source graph. Source bytes matched before and after that invocation and before HTML output. This checks the source and report binding at export time. Catalog health, authority, execution and future freshness remain unverified. This page can download a local plan form."
  }
  let footer = if author == Json::null() {
    "This page changes no work graph, draft, run, approval or result."
  } else {
    "This page edits a local dependency and timeout proposal, including input artifact edits. No source file, native draft, run, approval or result is changed."
  }
  let html =
    $|<!doctype html>
    $|<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
    $|<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
    $|<title>\{escape_html(report.graph_id)} · MoonFlow dependency explorer</title><style>\{@utf8.decode(style)}</style></head>
    $|<body><header><p class="eyebrow">MoonFlow · declared dependencies</p><h1>\{escape_html(report.graph_id)}</h1>
    $|<p>Original source snapshot: \{report.nodes.length()} work items · \{report.edge_count} prerequisite links · \{report.layers.length()} dependency depths</p>
    $|<p class="boundary">This is an offline declaration snapshot. Depths and links do not indicate readiness, execution, timing, authority or acceptance.</p>
    $|<details><summary>Snapshot identity and limits</summary><p>Contract: \{report.contract_id}</p>
    $|<p>Source graph identity (reported): <code>\{report.source_graph_digest}</code></p>
    $|<p>Exact imported graph-map file SHA-256: <code>\{escape_html(digest)}</code></p>
    $|<p>\{identity_help}</p></details></header>
    $|<main><section id="controls" class="controls" hidden aria-label="Explore graph">
    $|<label>Search IDs, products and operations<input id="search" type="search" placeholder="Search declared work"></label>
    $|<label>Product<select id="product"><option value="">All products</option>\{options(products)}</select></label>
    $|<label>Selected item<select id="focus"><option value="">Choose an item</option>\{options(graph.ids)}</select></label>
    $|<label>Show<select id="scope" disabled><option value="all">All work</option><option value="prerequisites">Selected + all prerequisites</option><option value="consumers">Selected + all downstream consumers</option></select></label>
    $|<button id="reset" type="button">Reset view</button></section>
    $|<p id="summary" role="status" aria-live="polite">Showing all \{report.nodes.length()} work items.</p>
    $|<p id="empty" hidden>No work items match these filters. Reset the view or change your search.</p>
    $|<section id="selection" class="selection" aria-label="Selected item details" hidden></section>
    $|\{editor_panel(author,options(graph.ids))}
    $|<noscript><p>JavaScript is disabled. The cards below show the original source graph, without saved edits. Search, closure selection and resumed plan changes need JavaScript.</p></noscript>
    $|<p class="print-note">Print view: the complete declared graph, regardless of screen filters.</p>
    $|<div id="graph">\{panels.to_string()}</div></main>
    $|<footer>MoonFlow topology inspection · \{footer}</footer>
    $|<script id="graph-data" type="application/json">\{data}</script><script>\{@utf8.decode(script)}</script></body></html>
  html + "\n"
}
