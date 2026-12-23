///|
#derive(Eq, Debug)
pub suberror CodepointMapError {
  InvalidRange(start~ : UInt32, end~ : UInt32)
}

///|
pub impl Show for CodepointMapError with fn output(self, logger) {
  match self {
    InvalidRange(start~, end~) =>
      logger.write_string("invalid codepoint range: \{start} > \{end}")
  }
}

///|
#derive(Eq, Debug)
struct CodepointMapEntry {
  start : UInt32
  end : UInt32
  descriptor : Descriptor
}

///|
pub fn CodepointMapEntry::new(
  start~ : UInt32,
  end~ : UInt32,
  descriptor~ : Descriptor,
) -> CodepointMapEntry raise CodepointMapError {
  guard start <= end else { raise InvalidRange(start~, end~) }
  { start, end, descriptor, }
}

///|
pub fn CodepointMapEntry::start(self : CodepointMapEntry) -> UInt32 {
  self.start
}

///|
pub fn CodepointMapEntry::end(self : CodepointMapEntry) -> UInt32 {
  self.end
}

///|
pub fn CodepointMapEntry::descriptor(self : CodepointMapEntry) -> Descriptor {
  self.descriptor
}

///|
/// A small ordered map from codepoint ranges to font descriptors.
#derive(Eq, Debug)
struct CodepointMap {
  list : Array[CodepointMapEntry]
}

///|
pub fn CodepointMap::new() -> CodepointMap {
  { list: [], }
}

///|
pub fn CodepointMap::add(
  self : CodepointMap,
  entry : CodepointMapEntry,
) -> Unit {
  self.list.push(entry)
}

///|
pub fn CodepointMap::get(
  self : CodepointMap,
  codepoint : UInt32,
) -> Descriptor? {
  let len = self.list.length()
  for forward_i in 0..<len {
    let index = len - forward_i - 1
    let entry = self.list[index]
    if entry.start <= codepoint && codepoint <= entry.end {
      return Some(entry.descriptor)
    }
  }
  None
}

///|
pub impl Hash for CodepointMap with fn hash_combine(self, hasher) {
  hasher.combine_int(self.list.length())
  for entry in self.list {
    hasher.combine_uint(entry.start)
    hasher.combine_uint(entry.end)
    Hash::hash_combine(entry.descriptor, hasher)
  }
}
