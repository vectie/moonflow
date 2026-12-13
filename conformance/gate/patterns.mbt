///|
/// The frozen boundary scanner predicates. Lookaround is checked on the
/// adjacent source characters in vocabulary(), as MoonBit uses RE2 syntax.
fn patterns() -> Map[String, @regexp.Regexp] raise {
  let result = Map([])
  result["DURABLE_NAME"] = @regexp.compile(
    "(?:Event|Projection|Request|Result|Receipt|Record|Store|Checkpoint|Outbox|Schedule|Authority|Review|Effect|Artifact|Evidence|Envelope)$",
    flags="",
  )
  result["STRUCT"] = @regexp.compile(
    "^(?:pub(?:\\(all\\))?\\s+)?struct\\s+(\\w+)\\s*\\{(.*?)^\\}",
    flags="ms",
  )
  result["FORBIDDEN_ID"] = @regexp.compile(
    "\\b(?:moonbook|bookkeeper|mooncast|moonfish|moonpack)\\b",
    flags="i",
  )
  result["PACK_VOCABULARY"] = @regexp.compile(
    "\\b(?:pack|pack_id|pack_version|pack_manifest|gate|gate_id|policy|policy_id)\\b",
    flags="i",
  )
  result["DOMAIN_CAMEL"] = @regexp.compile(
    "(?:Finance|Financial|AShare|Ashare|Stock|EquityResearch|AIGC|Aigc|Campaign|Scene|Shot|Storyboard|Animatic|VideoGeneration|VideoProduction)",
  )
  result["DOMAIN_VOCABULARY"] = @regexp.compile(
    "(?:finance|financial|a[_-]?share|stock|equity_research|aigc|campaign|scene|shot|storyboard|animatic|video_generation|video_production)",
    flags="i",
  )
  result["PRODUCT_BRANCH"] = @regexp.compile(
    "(?:(?:if|guard|match)\\b.{0,240}\\b(?:product_id|pack_id)\\b.{0,120}(?:==|!=|=>)\\s*\\\"|\\b(?:product_id|pack_id)\\b\\s*(?:==|!=)\\s*\\\")",
    flags="is",
  )
  result["SECRET_FIELD"] = @regexp.compile(
    "\\b(?:password|passwd|api_key|access_key|access_token|secret|token|private_key)\\b\\s*:",
    flags="i",
  )
  result["SAFE_SECRET_REF"] = @regexp.compile(
    "\\b(?:secret_ref|credential_ref|token_ref|key_ref)\\b",
    flags="i",
  )
  result["CREDENTIAL_VALUE"] = @regexp.compile(
    "(?:-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|\\bAKIA[0-9A-Z]{16}\\b|\\bgh[pousr]_[A-Za-z0-9_]{20,}\\b|\\bsk-[A-Za-z0-9_-]{20,}\\b|\\bBearer\\s+[A-Za-z0-9._~-]{20,}|\\beyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\b)",
    flags="i",
  )
  result["FLOW3_PUBLIC_DECLARATION"] = @regexp.compile(
    "^pub(?:\\((?:all|open)\\))?\\s+(?:struct|enum|suberror|trait|type)\\s+(\\w+)\\b",
    flags="m",
  )
  result["FLOW3_PUBLIC_VALUE"] = @regexp.compile(
    "^pub\\s+fn\\s+([a-z]\\w*)\\(",
    flags="m",
  )
  result["FLOW4A_PUBLIC_METHOD"] = @regexp.compile(
    "^pub\\s+fn\\s+([A-Z]\\w*::[a-z]\\w*)\\(",
    flags="m",
  )
  result["LATER_RUNTIME"] = @regexp.compile(
    "\\b(?:EffectIntent|OutboxStore|CheckpointStore|ScheduleStore|AuthorityAttestation)\\b",
    flags="",
  )
  result["FLOW4_PLUS_PUBLIC"] = @regexp.compile(
    "\\b(?:EventStore|RunHeadStore|CheckpointStore|ConflictQuarantine|EffectIntent|OutboxStore|ScheduleStore|AuthorityAttestation)\\b",
    flags="",
  )
  result["PUBLIC_SIDE_EFFECT_METHOD"] = @regexp.compile(
    "^(?:pub\\s+)?fn\\s+(?:\\w+::)?(?:apply|execute|dispatch|persist|schedule|grant|publish|deploy|install|activate|mutate|submit|cancel|reconcile)(?:\\b|_)",
    flags="m",
  )
  result["DECLARED_IDENTIFIER"] = @regexp.compile(
    "^(?:pub(?:\\((?:all|open)\\))?\\s+)?(?:async\\s+)?(?:fn\\s+((?:\\w+::)?\\w+)|(?:struct|enum|suberror|trait|type)\\s+(\\w+))\\b",
    flags="m",
  )
  result["FLOW4B_PLUS_IDENTIFIER"] = @regexp.compile(
    "(?:dispatch|execut(?:e|ion)|provider_?(?:submi(?:t|ssion)|call)|delivery_?(?:receipt|status)|schedul(?:e|ing|er)|retry_?policy|lease|fenc(?:e|ing)|authority_?grant|publish|publication|deploy(?:ment)?|install(?:ation)?|activat(?:e|ion)|capability_?(?:apply|application)|(?:^|_)ui|(?:^|_)dom|browser)",
    flags="i",
  )
  result["FLOW4B_PLUS_CALL"] = @regexp.compile(
    "\\b(?:provider|client|adapter)\\s*\\.\\s*(?:submit|call|execute|dispatch)\\s*\\(",
    flags="i",
  )
  result["FLOW5A_LATER_IDENTIFIER"] = @regexp.compile(
    "(?:effect|dispatch|execut(?:e|ion)|provider|schedul(?:e|ing|er)|worker|queue|retry|lease|broker|publish|publication|deliver|acknowledge|adapter|network|timer|orchestrat)",
    flags="i",
  )
  result["FLOW5A_BYPASS_IDENTIFIER"] = @regexp.compile(
    "^(?:accept|set_state|force|force_approve|skip_review|review_bypass|skip_authority|authority_bypass)$",
    flags="i",
  )
  result["FLOW5A_DUPLICATION_IDENTIFIER"] = @regexp.compile(
    "^(?:encode_wire_envelope|decode_wire_envelope|EnvelopeCodec|MemoryStore|FileSystemStore|StoredBatch|CheckpointRecord|ReplayResult|CommitRequest|OutboxIntent|StoragePort)$",
    flags="i",
  )
  result["FLOW5A_FORBIDDEN_VOCABULARY"] = @regexp.compile(
    "\\b(?:mooncode|moonflow|bookkeeper|moonwiki|three-gap|pack|finance|stock|target|video|shot|campaign)\\b",
    flags="i",
  )
  result["FLOW6A_FORBIDDEN_IDENTIFIER"] = @regexp.compile(
    "^(?:execute|apply|accept|force|send_now|retry_anyway|deliver|acknowledge|publish|ConcreteDispatcher|ProviderClient|NetworkClient)$",
    flags="i",
  )
  result["FLOW6A_DUPLICATION_IDENTIFIER"] = @regexp.compile(
    "^(?:encode_wire_envelope|decode_wire_envelope|EnvelopeCodec|MemoryStore|FileSystemStore|CheckpointRecord|ReplayResult|CommitRequest|OutboxIntent|StoragePort|GovernanceProjection|ReviewReceipt)$",
    flags="i",
  )
  result["FLOW6A_LATER_IDENTIFIER"] = @regexp.compile(
    "(?:schedule|scheduler|worker|cron|lease_service|user_interface|command_line|v2_bridge|flow7)",
    flags="i",
  )
  result["FLOW6A_EFFECT_CALL"] = @regexp.compile(
    "\\b(?:dispatcher|provider|client|adapter)\\s*\\.\\s*(?:execute|apply|dispatch|send|publish|retry|deliver|acknowledge)\\s*\\(",
    flags="i",
  )
  result["FLOW7A_FORBIDDEN_IDENTIFIER"] = @regexp.compile(
    "^(?:run|execute|apply|force|send|dispatch|retry_anyway|claim_anyway|now|sleep|tick|ConcreteTimer|ConcreteWorker|SchedulerDaemon|LeaseService|LockManager|WorkerLoop|HeartbeatProcess)$",
    flags="i",
  )
  result["FLOW7A_DUPLICATION_IDENTIFIER"] = @regexp.compile(
    "^(?:encode_wire_envelope|decode_wire_envelope|EnvelopeCodec|MemoryStore|FileSystemStore|CheckpointRecord|ReplayResult|CommitRequest|OutboxIntent|StoragePort|GovernanceProjection|ReviewReceipt|EffectIntent)$",
    flags="i",
  )
  result["FLOW7A_AMBIENT_CALL"] = @regexp.compile(
    "\\b(?:Date\\s*::\\s*now|Time\\s*::\\s*now|Math\\s*\\.\\s*random|random\\s*\\(|uuid\\s*\\(|getenv\\s*\\(|sleep\\s*\\()",
    flags="i",
  )
  result["FLOW7A_EFFECT_CALL"] = @regexp.compile(
    "\\b(?:dispatcher|outbox|provider|client|adapter)\\s*\\.\\s*(?:execute|apply|dispatch|send|publish|deliver|acknowledge|consume)\\s*\\(",
    flags="i",
  )
  result["FLOW7A_FORBIDDEN_VOCABULARY"] = @regexp.compile(
    "(?:mooncode|bookkeeper|user_interface|command_line|v2_bridge|finance|stock|aigc|campaign|storyboard|publisher|broker|destination|credential|secret_value)",
    flags="i",
  )

  result["METHOD"] = @regexp.compile("[a-zA-Z0-9_]+(?:::[a-zA-Z0-9_]+)?")
  result["VERSION"] = @regexp.compile(
    "^\\s*(?:record|schema|contract|registry|projection|envelope)_version\\s*:",
    flags="m",
  )
  result["BYPASS"] = @regexp.compile(
    "\"succeeded\"\\s*=>.{0,900}(?:status\\s*=\\s*Accepted|ItemAccepted)",
    flags="is",
  )
  result["STATUS"] = @regexp.compile("\\bstatus\\s*=\\s*Accepted\\b")
  result["REVIEW"] = @regexp.compile("\\bfn\\s+acceptance_review_event\\b")
  result["AUTH"] = @regexp.compile(
    "\\b(?:struct|enum|type)\\s+\\w*Attestation\\b|\\bnamed[_-]human\\b",
    flags="i",
  )
  result["FENCE"] = @regexp.compile("\\bfencing_token\\b")
  result["MANIFEST"] = @regexp.compile("\"([^\"\\n]+)\"")
  result["PACK_DEP"] = @regexp.compile(
    "(?:^|/)(?:packs?|pack-source)(?:/|$)",
    flags="i",
  )
  result
}
