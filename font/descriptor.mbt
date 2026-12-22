///|
/// A four-byte OpenType variation axis identifier.
#derive(Eq, Debug, Hash)
struct FontVariationId {
  a : Byte
  b : Byte
  c : Byte
  d : Byte
}

///|
pub fn FontVariationId::from_bytes(value : BytesView) -> FontVariationId? {
  guard value.length() == 4 else { return None }
  Some({ a: value[0], b: value[1], c: value[2], d: value[3], })
}

///|
pub fn FontVariationId::bytes(self : FontVariationId) -> Bytes {
  Bytes::from_array([self.a, self.b, self.c, self.d])
}

///|
#derive(Eq, Debug)
struct FontVariation {
  id : FontVariationId
  value : Double
}

///|
pub fn FontVariation::new(
  id~ : FontVariationId,
  value~ : Double,
) -> FontVariation {
  { id, value, }
}

///|
pub fn FontVariation::id(self : FontVariation) -> FontVariationId {
  self.id
}

///|
pub fn FontVariation::value(self : FontVariation) -> Double {
  self.value
}

///|
/// Pure font-discovery descriptor. Platform discovery adapters are deferred.
#derive(Eq, Debug)
struct Descriptor {
  family : String?
  style : String?
  codepoint : UInt32
  size : Float
  bold : Bool
  italic : Bool
  monospace : Bool
  variations : ReadOnlyArray[FontVariation]
}

///|
pub fn Descriptor::new(
  family? : String,
  style? : String,
  codepoint~ : UInt32 = 0U,
  size~ : Float = 0.0,
  bold~ : Bool = false,
  italic~ : Bool = false,
  monospace~ : Bool = false,
  variations~ : ArrayView[FontVariation] = [],
) -> Descriptor {
  {
    family,
    style,
    codepoint,
    size,
    bold,
    italic,
    monospace,
    variations: ReadOnlyArray::from_array(variations),
  }
}

///|
pub fn Descriptor::family(self : Descriptor) -> String? {
  self.family
}

///|
pub fn Descriptor::style(self : Descriptor) -> String? {
  self.style
}

///|
pub fn Descriptor::codepoint(self : Descriptor) -> UInt32 {
  self.codepoint
}

///|
pub fn Descriptor::size(self : Descriptor) -> Float {
  self.size
}

///|
pub fn Descriptor::bold(self : Descriptor) -> Bool {
  self.bold
}

///|
pub fn Descriptor::italic(self : Descriptor) -> Bool {
  self.italic
}

///|
pub fn Descriptor::monospace(self : Descriptor) -> Bool {
  self.monospace
}

///|
pub fn Descriptor::variations(
  self : Descriptor,
) -> ReadOnlyArray[FontVariation] {
  self.variations
}

///|
pub impl Hash for Descriptor with fn hash_combine(self, hasher) {
  hash_optional_string(hasher, self.family)
  hash_optional_string(hasher, self.style)
  hasher.combine_uint(self.codepoint)
  hasher.combine_uint(self.size.reinterpret_as_uint())
  hasher.combine_bool(self.bold)
  hasher.combine_bool(self.italic)
  hasher.combine_bool(self.monospace)
  hasher.combine_int(self.variations.length())
  for variation in self.variations {
    hasher.combine_uint(font_variation_id_to_uint(variation.id))
    hasher.combine_int64(variation.value.to_int64())
  }
}

///|
fn font_variation_id_to_uint(id : FontVariationId) -> UInt32 {
  (id.a.to_uint() << 24) |
  (id.b.to_uint() << 16) |
  (id.c.to_uint() << 8) |
  id.d.to_uint()
}

///|
fn hash_optional_string(hasher : Hasher, value : String?) -> Unit {
  match value {
    Some(text) => {
      hasher.combine_bool(true)
      hasher.combine_string(text)
    }
    None => hasher.combine_bool(false)
  }
}
