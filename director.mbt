///|
pub fn claim_class_rank(claim : String) -> Int32? {
  match claim {
    "observation" => Some(0)
    "research-evidence" => Some(1)
    "execution-result" => Some(2)
    "accepted-knowledge" => Some(3)
    "digital-artifact" => Some(4)
    "simulation-evidence" => Some(5)
    "scenario-qualified" => Some(6)
    "calibrated-digital-twin" => Some(7)
    "hardware-in-loop-qualified" => Some(8)
    "engineering-unit-qualified" => Some(9)
    "physical-readiness" => Some(10)
    "physical-effect-claim" => Some(11)
    _ => None
  }
}

///|
#derive(Debug, Eq, ToJson)
pub(all) struct DirectorRequirement {
  requirement_id : String
  product_id : String
  operation : String
  requested_authority : String
  input_contracts : Array[String]
  output_contracts : Array[String]
  required_claim : String
}

///|
#derive(Debug, Eq, ToJson)
pub(all) struct DirectorCandidateReview {
  adapter_id : String
  accepted : Bool
  reasons : Array[String]
}

///|
#derive(Debug, Eq, ToJson)
pub(all) struct DirectorDecision {
  contract_id : String
  requirement_id : String
  selected_adapter_id : String
  accepted : Bool
  reviews : Array[DirectorCandidateReview]
}

///|
pub fn decode_director_requirement(value : Json) -> DirectorRequirement raise {
  let fields = wire_object(value, "MoonFlow director requirement")
  {
    requirement_id: wire_string(fields, "requirement_id"),
    product_id: wire_string(fields, "product_id"),
    operation: wire_string(fields, "operation"),
    requested_authority: wire_string(fields, "requested_authority"),
    input_contracts: wire_strings(fields, "input_contracts"),
    output_contracts: wire_strings(fields, "output_contracts"),
    required_claim: wire_string(fields, "required_claim"),
  }
}

///|
pub fn decode_adapter_capabilities(
  value : Json,
) -> Array[AdapterCapability] raise {
  match value {
    Array(values) => values.map(value => validate_adapter_capability(value))
    Object(fields) =>
      match fields.get("contract_id") {
        Some(String(contract_id)) if contract_id ==
          capability_catalog_contract_v1() =>
          decode_capability_catalog_v1(value).adapter_capabilities()
        Some(String(contract_id)) =>
          fail("unsupported MoonFlow capability contract: \{contract_id}")
        _ => fail("MoonFlow capability object requires a supported contract_id")
      }
    _ =>
      fail(
        "MoonFlow capabilities must be a legacy JSON array or capability catalog",
      )
  }
}

///|
fn candidate_reasons(
  capability : AdapterCapability,
  requirement : DirectorRequirement,
) -> Array[String] {
  let reasons : Array[String] = []
  if capability.product_id != requirement.product_id {
    reasons.push("product owner mismatch")
  }
  if !capability.operations.contains(requirement.operation) {
    reasons.push("operation unsupported")
  }
  if !capability.authority_classes.contains(requirement.requested_authority) {
    reasons.push("authority unsupported")
  }
  if !capability.supports_reconcile {
    reasons.push("reconciliation unsupported")
  }
  if !capability.healthy {
    reasons.push("adapter unhealthy")
  }
  for contract in requirement.input_contracts {
    if !capability.input_contracts.contains(contract) {
      reasons.push("input contract unsupported: \{contract}")
    }
  }
  for contract in requirement.output_contracts {
    if !capability.output_contracts.contains(contract) {
      reasons.push("output contract unsupported: \{contract}")
    }
  }
  match
    (
      claim_class_rank(capability.claim_ceiling),
      claim_class_rank(requirement.required_claim),
    ) {
    (Some(ceiling), Some(required)) =>
      if ceiling < required {
        reasons.push("required claim exceeds adapter ceiling")
      }
    (_, None) => reasons.push("required claim is unsupported")
    (None, _) => reasons.push("adapter claim ceiling is unsupported")
  }
  reasons
}

///|
pub fn select_adapter(
  capabilities : Array[AdapterCapability],
  requirement : DirectorRequirement,
) -> DirectorDecision {
  let reviews : Array[DirectorCandidateReview] = []
  let mut selected_adapter_id = ""
  for capability in capabilities {
    let reasons = candidate_reasons(capability, requirement)
    let accepted = reasons.is_empty()
    reviews.push({ adapter_id: capability.adapter_id, accepted, reasons, })
    if accepted && selected_adapter_id.is_empty() {
      selected_adapter_id = capability.adapter_id
    }
  }
  {
    contract_id: "moonflow.director-decision.v1",
    requirement_id: requirement.requirement_id,
    selected_adapter_id,
    accepted: !selected_adapter_id.is_empty(),
    reviews,
  }
}

///|
pub fn director_requirement_for_item(item : RuntimeItem) -> DirectorRequirement {
  {
    requirement_id: "requirement-\{item.work_item_id}-a\{item.attempt_count + 1}",
    product_id: item.product_id,
    operation: item.operation,
    requested_authority: item.requested_authority,
    input_contracts: item.input_contracts.copy(),
    output_contracts: item.output_contracts.copy(),
    required_claim: item.required_claim,
  }
}

///|
pub fn director_input_artifacts(
  projection : RunProjection,
  item : RuntimeItem,
) -> Array[String] {
  let artifacts = item.input_artifacts.copy()
  for dependency_id in item.depends_on {
    match projection.find_item(dependency_id) {
      Some(dependency) if dependency.status == Accepted =>
        for artifact in dependency.artifacts {
          if !artifacts.contains(artifact) {
            artifacts.push(artifact)
          }
        }
      _ => ()
    }
  }
  artifacts
}

///|
pub fn director_request_for_item(
  projection : RunProjection,
  item : RuntimeItem,
  input_digest : String,
  recorded_at : String,
) -> AdapterRequest {
  let attempt_number = item.attempt_count + 1
  let attempt_id = "attempt-\{item.work_item_id}-\{attempt_number}"
  {
    request_id: "request-\{projection.run_id}-\{item.work_item_id}-a\{attempt_number}",
    run_id: projection.run_id,
    book_id: projection.book_id,
    work_item_id: item.work_item_id,
    declaration_id: item.declaration_id,
    attempt_id,
    idempotency_key: "\{projection.run_id}/\{item.work_item_id}/\{attempt_number}/\{input_digest}",
    product_id: item.product_id,
    operation: item.operation,
    requested_authority: item.requested_authority,
    acceptance_criteria: item.acceptance_criteria.copy(),
    input_contracts: item.input_contracts.copy(),
    output_contracts: item.output_contracts.copy(),
    required_claim: item.required_claim,
    input_digest,
    input_artifacts: director_input_artifacts(projection, item),
    timeout_ms: item.timeout_ms,
    created_at: recorded_at,
  }
}

///|
pub fn director_success_result_for_item(
  item : RuntimeItem,
  output_digest : String,
  output_artifacts : Array[String],
  recorded_at : String,
) -> AdapterResult {
  {
    result_id: "result-\{item.active_attempt_id}-succeeded",
    request_id: item.request_id,
    attempt_id: item.active_attempt_id,
    idempotency_key: item.idempotency_key,
    product_id: item.product_id,
    external_job_id: "local-\{item.active_attempt_id}",
    status: Succeeded,
    output_digest,
    output_artifacts,
    error_kind: "",
    compensable: false,
    recorded_at,
  }
}

///|
#derive(Debug, Eq, Compare, Hash, ToJson)
pub(all) enum DirectorFailureClass {
  TransientFailure
  QualityRejection
  AuthorityDenial
  PermanentIncompatibility
  UnknownOutcome
}

///|
pub fn DirectorFailureClass::id(self : DirectorFailureClass) -> String {
  match self {
    TransientFailure => "transient-failure"
    QualityRejection => "quality-rejection"
    AuthorityDenial => "authority-denial"
    PermanentIncompatibility => "permanent-incompatibility"
    UnknownOutcome => "unknown-outcome"
  }
}

///|
#derive(Debug, Eq, ToJson)
pub(all) struct DirectorRetryDecision {
  failure_class : DirectorFailureClass
  action : String
  preserves_attempt_evidence : Bool
  reuses_idempotency_lineage : Bool
  requires_reconciliation : Bool
}

///|
pub fn director_retry_decision(
  failure_class : DirectorFailureClass,
) -> DirectorRetryDecision {
  {
    failure_class,
    action: match failure_class {
      TransientFailure => "retry-with-backoff"
      QualityRejection => "revise-input-or-procedure"
      AuthorityDenial => "request-scoped-authority-or-stop"
      PermanentIncompatibility => "select-another-compatible-adapter-or-block"
      UnknownOutcome => "reconcile-before-any-retry"
    },
    preserves_attempt_evidence: true,
    reuses_idempotency_lineage: true,
    requires_reconciliation: failure_class == UnknownOutcome,
  }
}
