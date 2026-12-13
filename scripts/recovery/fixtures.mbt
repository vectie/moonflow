///|
/// Synthetic fixtures only. Executable and workspace bindings are set for each run.
fn fixtures() -> Json raise {
  let data =
    #|{
    #|  "runtime/graph.json": {
    #|    "contract_id": "moonsuite.work-model.v1",
    #|    "graph_id": "recovery-smoke-r1",
    #|    "book_id": "recovery",
    #|    "declaration_revision": "r1",
    #|    "source_digest": "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    #|    "items": [
    #|      {
    #|        "work_item_id": "work-recovery",
    #|        "declaration_id": "recovery",
    #|        "product_id": "moonwiki",
    #|        "status": "ready",
    #|        "depends_on": [],
    #|        "acceptance_criteria": [
    #|          "durable output identity is preserved"
    #|        ],
    #|        "requested_authority": "observe",
    #|        "operation": "recovery-smoke",
    #|        "input_contracts": [
    #|          "moonsuite.goal.v1"
    #|        ],
    #|        "output_contracts": [
    #|          "moonwiki.evidence-bundle.v1"
    #|        ],
    #|        "required_claim": "research-evidence",
    #|        "input_artifacts": [
    #|          "books/recovery/goal.txt"
    #|        ],
    #|        "timeout_ms": 30000,
    #|        "attempt_count": 0,
    #|        "blocker": ""
    #|      }
    #|    ],
    #|    "recorded_at": "2026-07-12T10:00:00Z"
    #|  },
    #|  "runtime/capabilities.json": [
    #|    {
    #|      "adapter_id": "moonwiki-recovery-smoke-v1",
    #|      "product_id": "moonwiki",
    #|      "protocol": "moonflow.adapter.v1",
    #|      "operations": [
    #|        "recovery-smoke"
    #|      ],
    #|      "authority_classes": [
    #|        "observe"
    #|      ],
    #|      "input_contracts": [
    #|        "moonsuite.goal.v1"
    #|      ],
    #|      "output_contracts": [
    #|        "moonwiki.evidence-bundle.v1"
    #|      ],
    #|      "claim_ceiling": "research-evidence",
    #|      "healthy": true,
    #|      "supports_cancel": true,
    #|      "supports_reconcile": true
    #|    }
    #|  ],
    #|  "runtime/manifest.json": {
    #|    "contract_id": "moonflow.unattended-manifest.v3",
    #|    "gate_executable": "",
    #|    "gate_arguments": [
    #|      "gate"
    #|    ],
    #|    "max_cycles": 10,
    #|    "drivers": [
    #|      {
    #|        "adapter_id": "moonwiki-recovery-smoke-v1",
    #|        "executable": "",
    #|        "arguments": [
    #|          "adapter",
    #|          "--workspace",
    #|          "{workspace}",
    #|          "--request",
    #|          "{request}",
    #|          "--result",
    #|          "{result}",
    #|          "--artifact",
    #|          "books/recovery/drafts/output.json"
    #|        ],
    #|        "draft_output_artifacts": [
    #|          "books/recovery/drafts/output.json"
    #|        ],
    #|        "expected_output_artifacts": [
    #|          "books/recovery/output.json"
    #|        ],
    #|        "attestor_id": "moonwiki-recovery-attestor-v1",
    #|        "attestor_executable": "",
    #|        "attestor_arguments": [
    #|          "attestor",
    #|          "--workspace",
    #|          "{workspace}",
    #|          "--request",
    #|          "{request}",
    #|          "--result",
    #|          "{result}",
    #|          "--attestation",
    #|          "{attestation}",
    #|          "--attestor-id",
    #|          "moonwiki-recovery-attestor-v1",
    #|          "--draft",
    #|          "{draft}",
    #|          "--final",
    #|          "{final}"
    #|        ],
    #|        "reviewer_id": "independent-recovery-reviewer",
    #|        "reviewer_executable": "",
    #|        "reviewer_arguments": [
    #|          "reviewer",
    #|          "--workspace",
    #|          "{workspace}",
    #|          "--review-packet",
    #|          "{review}"
    #|        ],
    #|        "review_authority_id": "recovery-review-policy-v1",
    #|        "budget_request": {
    #|          "model_tokens": 1,
    #|          "tool_calls": 1,
    #|          "storage_bytes": 4096,
    #|          "attempts": 1,
    #|          "concurrency": 1
    #|        }
    #|      }
    #|    ],
    #|    "observer_executable": "",
    #|    "observer_arguments": [
    #|      "observer"
    #|    ]
    #|  },
    #|  "runtime/envelope.json": {
    #|    "contract_id": "moongate.autonomy-envelope.v1",
    #|    "envelope_id": "recovery-envelope",
    #|    "mode": "unattended-digital",
    #|    "goal_ref": "books/recovery/goal.txt",
    #|    "workspace_root": "",
    #|    "grants": [
    #|      {
    #|        "product_id": "moonwiki",
    #|        "operations": [
    #|          "recovery-smoke"
    #|        ],
    #|        "authority_ceiling": "observe",
    #|        "claim_ceiling": "research-evidence",
    #|        "artifact_prefixes": [
    #|          "books/recovery"
    #|        ]
    #|      }
    #|    ],
    #|    "budget": {
    #|      "model_tokens": 10,
    #|      "tool_calls": 10,
    #|      "storage_bytes": 100000,
    #|      "attempts": 10,
    #|      "concurrency": 1
    #|    },
    #|    "external_effects_allowed": false,
    #|    "physical_effects_allowed": false,
    #|    "granted_by": "fixture-owner",
    #|    "source_digest": "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    #|    "recorded_at": "2026-07-12T10:00:00Z",
    #|    "expires_at": "2026-07-13T10:00:00Z",
    #|    "revoked": false
    #|  },
    #|  "runtime/usage.json": {
    #|    "model_tokens": 0,
    #|    "tool_calls": 0,
    #|    "storage_bytes": 0,
    #|    "attempts": 0,
    #|    "concurrency": 0
    #|  },
    #|  "helper/runtime/request.json": {
    #|    "request_id": "soak-helper-request",
    #|    "product_id": "moonclaw",
    #|    "operation": "implement-helper-tools",
    #|    "output_contracts": [
    #|      "moonclaw.software-result.v1"
    #|    ]
    #|  },
    #|  "helper/runtime/result.json": {
    #|    "result_id": "soak-helper-result",
    #|    "product_id": "moonclaw",
    #|    "output_digest": "sha256:soak-draft",
    #|    "output_artifacts": [
    #|      "drafts/reserve.json"
    #|    ]
    #|  },
    #|  "helper/drafts/reserve.json": {
    #|    "contract_id": "moonclaw.software-result.v1",
    #|    "product_id": "moonclaw",
    #|    "change_summary": "Provide a bounded reserve margin helper.",
    #|    "implementation": {
    #|      "language": "moonsuite-helper-dsl.v1",
    #|      "functions": [
    #|        {
    #|          "name": "reserve_margin",
    #|          "operation": "subtract",
    #|          "inputs": [
    #|            "available",
    #|            "required"
    #|          ]
    #|        }
    #|      ]
    #|    },
    #|    "test_vectors": [
    #|      {
    #|        "case_id": "nominal",
    #|        "function": "reserve_margin",
    #|        "inputs": {
    #|          "available": 100,
    #|          "required": 30
    #|        },
    #|        "expected": 70
    #|      }
    #|    ],
    #|    "negative_cases": [
    #|      {
    #|        "case_id": "deficit",
    #|        "function": "reserve_margin",
    #|        "inputs": {
    #|          "available": 20,
    #|          "required": 30
    #|        },
    #|        "expected": -10
    #|      }
    #|    ],
    #|    "criteria_preserved": true,
    #|    "physical_readiness": false
    #|  },
    #|  "model/books/model-loss/goal.txt": {
    #|    "goal": "prove safe model loss"
    #|  },
    #|  "model/runtime/request.json": {
    #|    "contract_id": "moonflow.adapter-request.v1",
    #|    "request_id": "request-model-loss",
    #|    "attempt_id": "attempt-model-loss-1",
    #|    "idempotency_key": "model-loss/attempt-1",
    #|    "run_id": "model-loss",
    #|    "work_item_id": "work-model-loss",
    #|    "declaration_id": "model-loss",
    #|    "product_id": "moonwiki",
    #|    "requested_authority": "observe",
    #|    "acceptance_criteria": [
    #|      "model loss cannot fabricate evidence"
    #|    ],
    #|    "operation": "research-goal",
    #|    "input_contracts": [
    #|      "moonsuite.goal.v1"
    #|    ],
    #|    "output_contracts": [
    #|      "moonwiki.evidence-bundle.v1"
    #|    ],
    #|    "required_claim": "research-evidence",
    #|    "input_artifacts": [
    #|      "books/model-loss/goal.txt"
    #|    ],
    #|    "created_at": "2026-07-12T10:02:00Z"
    #|  },
    #|  "budget/runtime/event.json": {
    #|    "contract_id": "moongate.autonomy-event-request.v1",
    #|    "event_id": "budget-exhaustion-event",
    #|    "run_id": "recovery-smoke-r1",
    #|    "product_id": "moonwiki",
    #|    "operation": "recovery-smoke",
    #|    "requested_authority": "observe",
    #|    "claim": "research-evidence",
    #|    "artifact_paths": [
    #|      "books/recovery/output.json"
    #|    ],
    #|    "external_destination": "",
    #|    "budget_request": {
    #|      "model_tokens": 1,
    #|      "tool_calls": 1,
    #|      "storage_bytes": 4096,
    #|      "attempts": 1,
    #|      "concurrency": 1
    #|    },
    #|    "recorded_at": "2026-07-12T10:02:00Z"
    #|  }
    #|}
  @json.parse(data, reject_duplicate_keys=true)
}
