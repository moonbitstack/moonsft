///|
/// Errors raised when reading or writing a Safetensors container or shard index.
#derive(Eq, @debug.Debug)
pub(all) suberror SftError {
  Refused(String)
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
