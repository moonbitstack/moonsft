// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Fluent builder and typed reader for Safetensors `__metadata__` string maps.
pub struct MetaBuilder {
  entries : Map[String, String]
}

///|
/// Create an empty `MetaBuilder`.
pub fn MetaBuilder::new() -> MetaBuilder {
  { entries: Map([]), }
}

///|
/// Create a `MetaBuilder` seeded from an existing metadata map.
pub fn MetaBuilder::from_map(m : Map[String, String]) -> MetaBuilder {
  { entries: m.copy(), }
}

///|
/// Set the checkpoint format tag (e.g. `"pt"`, `"mlx"`, `"mbt"`).
pub fn MetaBuilder::format(self : MetaBuilder, value : String) -> MetaBuilder {
  self.entries["format"] = value
  self
}

///|
/// Set the model architecture identifier (e.g. `"llama"`, `"qwen2"`).
pub fn MetaBuilder::arch(self : MetaBuilder, value : String) -> MetaBuilder {
  self.entries["arch"] = value
  self
}

///|
/// Set the training step number.
pub fn MetaBuilder::step(self : MetaBuilder, value : Int64) -> MetaBuilder {
  self.entries["step"] = value.to_string()
  self
}

///|
/// Set the LoRA rank.
pub fn MetaBuilder::lora_rank(self : MetaBuilder, value : Int32) -> MetaBuilder {
  self.entries["lora_rank"] = value.to_string()
  self
}

///|
/// Set the LoRA scaling factor alpha.
pub fn MetaBuilder::lora_alpha(
  self : MetaBuilder,
  value : Double,
) -> MetaBuilder {
  self.entries["lora_alpha"] = value.to_string()
  self
}

///|
/// Set the quantization descriptor (e.g. `"fp8_e4m3"`, `"mxfp4"`).
pub fn MetaBuilder::quantization(
  self : MetaBuilder,
  value : String,
) -> MetaBuilder {
  self.entries["quantization"] = value
  self
}

///|
/// Set an arbitrary string key-value entry.
pub fn MetaBuilder::set(
  self : MetaBuilder,
  key : String,
  value : String,
) -> MetaBuilder {
  self.entries[key] = value
  self
}

///|
/// Read the raw value for `key`.
pub fn MetaBuilder::get(self : MetaBuilder, key : String) -> String? {
  self.entries.get(key)
}

///|
/// Read the `"format"` entry.
pub fn MetaBuilder::get_format(self : MetaBuilder) -> String? {
  self.entries.get("format")
}

///|
/// Read the `"arch"` entry.
pub fn MetaBuilder::get_arch(self : MetaBuilder) -> String? {
  self.entries.get("arch")
}

///|
/// Parse the `"step"` entry as `Int64`.
pub fn MetaBuilder::get_step(self : MetaBuilder) -> Int64? {
  match self.entries.get("step") {
    Some(s) => {
      let val = @moonjson.loads(s, flavor=@moonjson.strict) catch {
        _ => return None
      }
      @moonjson.as_int64(val)
    }
    None => None
  }
}

///|
/// Parse the `"lora_rank"` entry as `Int32`.
pub fn MetaBuilder::get_lora_rank(self : MetaBuilder) -> Int32? {
  match self.entries.get("lora_rank") {
    Some(s) => {
      let val = @moonjson.loads(s, flavor=@moonjson.strict) catch {
        _ => return None
      }
      @moonjson.as_int(val)
    }
    None => None
  }
}

///|
/// Parse the `"lora_alpha"` entry as `Double`.
pub fn MetaBuilder::get_lora_alpha(self : MetaBuilder) -> Double? {
  match self.entries.get("lora_alpha") {
    Some(s) => {
      let val = @moonjson.loads(s, flavor=@moonjson.strict) catch {
        _ => return None
      }
      @moonjson.as_double(val)
    }
    None => None
  }
}

///|
/// Read the `"quantization"` entry.
pub fn MetaBuilder::get_quantization(self : MetaBuilder) -> String? {
  self.entries.get("quantization")
}

///|
/// Return a copy of the built string metadata map.
pub fn MetaBuilder::build(self : MetaBuilder) -> Map[String, String] {
  self.entries.copy()
}
