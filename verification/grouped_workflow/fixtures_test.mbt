///|
fn plan_diamond_graph() -> Json {
  let items = [
    ("root", []),
    ("left", ["root"]),
    ("right", ["root"]),
    ("join", ["left", "right"]),
  ].map(pair => {
    let (id, dependencies) = pair
    (
      {
        "work_item_id": id,
        "declaration_id": id,
        "product_id": "moonmold",
        "requested_authority": "workspace-mutation",
        "acceptance_criteria": ["Review the exact " + id + " artifact"],
        "operation": "moonmold/spatial.operation.execute@0.2.0",
        "input_contracts": ["moonmold/spatial-operation-request@1.0.0"],
        "output_contracts": ["moonmold/spatial-operation-receipt@1.0.0"],
        "required_claim": "digital-artifact",
        "input_artifacts": ["requests/" + id + ".json"],
        "timeout_ms": 60000,
        "depends_on": dependencies,
      } : Json)
  })
  {
    "contract_id": "moonsuite.work-model.v1",
    "graph_id": "diamond-r1",
    "book_id": "fixture-plan",
    "declaration_revision": "r1",
    "source_digest": "sha256:fixture-source",
    "items": items,
    "recorded_at": "2026-07-31T00:00:00Z",
  }
}

///|
fn conformance_source_bundle(
  status~ : String = "healthy",
  valid_until~ : String = "2026-08-01T00:00:00Z",
) -> Json {
  {
    "contract_id": "moonflow.capability-source-bundle.v1",
    "catalog_id": "installed-packs-2026-07-31",
    "compiled_at": "2026-07-31T00:00:00Z",
    "pack_manifests": [
      {
        "id": "moonmold",
        "product_id": "moonmold",
        "version": "0.2.0",
        "schemas": [
          {
            "id": "spatial-operation-request",
            "version": "1.0.0",
            "path": "schemas/spatial-operation-request.schema.json",
          },
          {
            "id": "spatial-operation-receipt",
            "version": "1.0.0",
            "path": "schemas/spatial-operation-receipt.schema.json",
          },
        ],
        "tools": [
          {
            "id": "spatial.operation.execute",
            "owner_product": "moonmold",
            "input_schema_id": "spatial-operation-request",
            "output_schema_id": "spatial-operation-receipt",
            "authority": "WorkspaceMutation",
            "idempotent": true,
            "evidence_outputs": ["records/operations", "artifacts/models"],
            "review_required": true,
          },
        ],
      },
    ],
    "adapter_declarations": [
      {
        "contract_id": "moonflow.adapter-declaration.v1",
        "adapter_id": "moonmold-pack-local-v1",
        "product_id": "moonmold",
        "pack_id": "moonmold",
        "pack_version": "0.2.0",
        "protocol": "moonflow.adapter.v2",
        "operations": [
          {
            "operation_id": "spatial.operation.execute",
            "claim_ceiling": "digital-artifact",
            "supports_cancel": true,
            "supports_reconcile": true,
          },
        ],
      },
    ],
    "health_attestations": [
      {
        "contract_id": "moonflow.adapter-health.v1",
        "adapter_id": "moonmold-pack-local-v1",
        "product_id": "moonmold",
        "pack_id": "moonmold",
        "pack_version": "0.2.0",
        "protocol": "moonflow.adapter.v2",
        "status": status,
        "checked_at": "2026-07-30T23:59:00Z",
        "valid_until": valid_until,
        "operation_refs": ["moonmold/spatial.operation.execute@0.2.0"],
        "evidence_ref": "health/moonmold-pack-local-v1.json",
        "evidence_digest": "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      },
    ],
  }
}

///|
fn workflow_payload_spec(
  ids~ : Array[String] = ["root", "left", "right", "join"],
) -> Json {
  {
    "contract_id": "moonflow.workflow-payload-plan.v1",
    "records_pointer": "/jobs",
    "record_id_pointer": "/id",
    "steps": ids.map(id => {
      (
        {
          "template_work_item_id": id,
          "request_template": {
            "request_id": "unset",
            "step": "unset",
            "job": "unset",
            "data": null,
            "unchanged": { "constant": true },
          },
          "bindings": [
            {
              "target_pointer": "/request_id",
              "value_pointer": "/work_item_id",
            },
            { "target_pointer": "/step", "value_pointer": "/step_id" },
            { "target_pointer": "/job", "value_pointer": "/record_id" },
            { "target_pointer": "/data", "value_pointer": "/record/data" },
          ],
        } : Json)
    }),
  }
}
