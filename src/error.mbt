///|
/// Errors raised when reading or writing a Safetensors container or shard index.
///
/// `Refused` reports malformed input with the reason that failed; `Exceeded`
/// reports a size limit such as `max_header_size`.
#derive(Eq, @debug.Debug)
pub(all) suberror SftError {
  /// Input violates the format and the message names the failed check.
  Refused(String)
  /// Input asks for a size beyond a configured limit.
  Exceeded(String)
}

///|
pub impl Show for SftError with fn output(self, logger) {
  match self {
    Refused(msg) => {
      logger.write_string("Refused(")
      logger.write_string(msg)
      logger.write_string(")")
    }
    Exceeded(msg) => {
      logger.write_string("Exceeded(")
      logger.write_string(msg)
      logger.write_string(")")
    }
  }
}
