///|
async fn publish(report : Json, data : Bytes, path : String) -> Unit {
  guard report is Object(map) else { fail("invalid report") }
  create(path, data)
  map["output"] = Json(path)
  map["saved_worksheet"] = Json(true)
}

///|
async fn run(args : Array[String]) -> Int32 {
  match args {
    ["graph_explorer", path, out, .. args] => {
      graph_export(path, out, args.to_owned())
      0
    }
    ["history_explorer", path, out] => {
      history_export(path, out)
      0
    }
    ["review_return", action, file, .. opts] => {
      review_return(action, file, opts.to_owned())
      0
    }
    ["review_packet", root, .. opts] => {
      export_packet(root, opts.to_owned())
      0
    }
    ["batch_pause", mode, root, .. opts] => batch(mode, root, opts.to_owned())
    ["verify_retained", "--source", root, "--cli", cli] => {
      println(display(retained(root, cli)))
      0
    }
    [
      "verify_shared_table_plan",
      "--cli",
      cli,
      "--workspace-parent",
      root,
      .. other,
    ] => {
      study(cli, root, other.to_owned())
      0
    }
    ["shared_table_plan", .. rest] => shared_command(rest.to_owned())
    ["worksheet_merge", .. rest] => merge_command(rest.to_owned())
    ["input_rebindings", .. tail] => {
      let values = tail.to_owned()
      let pretty = if values.search("--text") is Some(i) {
        ignore(values.remove(i))
        true
      } else {
        false
      }
      let report = match values {
        ["inventory", path] => inventory(sheet(read(path)))
        ["preview", path, spec] => rebind(sheet(read(path)), read(spec)).0
        ["rebind", path, spec, dest] => {
          let (report, data) = rebind(sheet(read(path)), read(spec))
          publish(report, data, dest)
          report
        }
        _ =>
          fail(
            "inventory WORKSHEET | preview WORKSHEET MAPPING | rebind WORKSHEET MAPPING FRESH_OUTPUT [--text]",
          )
      }
      println(if pretty { pretty_report(report) } else { display(report) })
      0
    }
    _ => fail("expected an authoring command")
  }
}

///|
async fn main {
  let code = run(@env.args()[1:].to_owned()) catch {
    e => {
      @stdio.stderr.write(e.to_string() + "\n")
      2
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
