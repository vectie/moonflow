///|
/// Construction failures are values so callers can reject proposals without side effects.
#derive(Eq, Debug)
#warnings("-unused_constructor")
pub enum AuthorizationError {
  Blank(String)
  Negative(String)
  IncompleteOption(String)
  DuplicateEvidence(String)
  TupleMismatch(String)
  OutsideGovernanceWindow
  OutsideDispatchWindow
  InvalidInterval(String)
  CausalMismatch(String)
  CanonicalCodecError(String)
  ContentReferenceMismatch(String)
  ReplayConflict(String)
  PreviousDigestMismatch(String)
  ProducerMismatch(String)
  ControlMismatch(String)
  EligibilityMismatch(String)
  GovernanceMismatch(String)
  ProofMismatch(String)
  DispatchIneligible(String)
}

///|
fn nonblank(value : String, field : String) -> Result[Unit, AuthorizationError] {
  if value.trim().is_empty() {
    Err(Blank(field))
  } else {
    Ok(())
  }
}

///|
#warnings("-unused_value")
fn nonnegative(
  value : Int64,
  field : String,
) -> Result[Unit, AuthorizationError] {
  if value < 0L {
    Err(Negative(field))
  } else {
    Ok(())
  }
}
