///|
/// Closed failures for the domain-neutral retry-plan proposal contract.
#derive(Eq, Debug)
pub(all) suberror RetryAuthorityError {
  Malformed(field~ : String)
  IdentityMismatch(field~ : String)
  DigestMismatch(field~ : String)
  BoundViolation(field~ : String)
}
