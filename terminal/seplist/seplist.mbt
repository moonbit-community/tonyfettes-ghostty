///|
/// A colon-vs-semicolon separator bitset built through `init_empty`/`set` and
/// read through `is_set`/`count`. Its immutable representation is public so the
/// parser's by-value CSI payload can embed this shared metadata. Construction
/// remains package-private. An immutable `UInt64` newtype — like
/// upstream's `SepList = std.StaticBitSet(MAX_PARAMS)` (an `IntegerBitSet`, i.e.
/// an inline integer value), `set` returns a new bitset and the holder rebinds
/// its field, so the value is unboxed with no per-sequence heap allocation.
///
/// Lives in its own leaf package so the SGR parser can read separator runs
/// without importing the whole VT `parser` state machine (the only thing `sgr`
/// needed from `parser` was this type). Mirrors how upstream `sgr.zig` reaches
/// for `Parser.zig`'s `SepList`, but as a shared dependency rather than a
/// back-reference.
#derive(Debug)
pub struct SepList(UInt64)

///|
pub fn SepList::init_empty() -> SepList {
  0UL
}

///|
pub fn SepList::set(self : SepList, index : Int32) -> SepList {
  self.0 | (1UL << index)
}

///|
pub fn SepList::is_set(self : SepList, index : Int32) -> Bool {
  (self.0 & (1UL << index)) != 0UL
}

///|
/// Number of separators set. `set` only ever targets indices below the param
/// cap, so the high bits stay clear and a full-word popcount equals the count.
pub fn SepList::count(self : SepList) -> Int32 {
  self.0.popcnt()
}

///|
#deprecated("Use `Debug::to_repr` instead", skip_current_package=true)
#doc(hidden)
pub extend SepList with @debug.Debug::{to_repr}
