///|
#derive(Eq, Debug)
pub(all) enum AtlasFormat {
  Grayscale
  Bgr
  Bgra
}

///|
pub fn AtlasFormat::depth(self : AtlasFormat) -> Byte {
  match self {
    Grayscale => 1
    Bgr => 3
    Bgra => 4
  }
}

///|
#derive(Eq, Debug)
priv struct AtlasNode {
  mut x : UInt32
  y : UInt32
  mut width : UInt32
}

///|
#derive(Eq, Debug)
pub suberror AtlasError {
  AtlasFull
  CannotShrink(current~ : UInt32, requested~ : UInt32)
  RegionOutOfBounds
  IncompatibleFormat(expected~ : AtlasFormat, actual~ : AtlasFormat)
}

///|
pub impl Show for AtlasError with fn output(self, logger) {
  match self {
    AtlasFull => logger.write_string("atlas is full")
    CannotShrink(current~, requested~) =>
      logger.write_string("atlas cannot shrink from \{current} to \{requested}")
    RegionOutOfBounds => logger.write_string("atlas region is out of bounds")
    IncompatibleFormat(expected~, actual~) =>
      logger.write_string(
        "incompatible atlas format: expected \{Repr(expected)}, got \{Repr(actual)}",
      )
  }
}

///|
#derive(Eq, Debug)
struct AtlasRegion {
  x : UInt32
  y : UInt32
  width : UInt32
  height : UInt32
}

///|
pub fn AtlasRegion::new(
  x~ : UInt32,
  y~ : UInt32,
  width~ : UInt32,
  height~ : UInt32,
) -> AtlasRegion {
  { x, y, width, height, }
}

///|
pub fn AtlasRegion::x(self : AtlasRegion) -> UInt32 {
  self.x
}

///|
pub fn AtlasRegion::y(self : AtlasRegion) -> UInt32 {
  self.y
}

///|
pub fn AtlasRegion::width(self : AtlasRegion) -> UInt32 {
  self.width
}

///|
pub fn AtlasRegion::height(self : AtlasRegion) -> UInt32 {
  self.height
}

///|
#derive(Eq, Debug)
struct Atlas {
  mut data : Array[Byte]
  mut size : UInt32
  nodes : Array[AtlasNode]
  format : AtlasFormat
  mut modified : UInt32
  mut resized : UInt32
}

///|
pub fn Atlas::data(self : Atlas) -> ArrayView[Byte] {
  self.data
}

///|
pub fn Atlas::size(self : Atlas) -> UInt32 {
  self.size
}

///|
pub fn Atlas::format(self : Atlas) -> AtlasFormat {
  self.format
}

///|
pub fn Atlas::modified(self : Atlas) -> UInt32 {
  self.modified
}

///|
pub fn Atlas::resized(self : Atlas) -> UInt32 {
  self.resized
}

///|
pub fn Atlas::new(size : UInt32, format : AtlasFormat) -> Atlas {
  let depth = format.depth().to_uint()
  let result = {
    data: Array::make((size * size * depth).reinterpret_as_int(), b'\x00'),
    size,
    nodes: [],
    format,
    modified: 0U,
    resized: 0U,
  }
  result.clear()
  result
}

///|
pub fn Atlas::reserve(
  self : Atlas,
  width~ : UInt32,
  height~ : UInt32,
) -> AtlasRegion raise AtlasError {
  if width == 0U && height == 0U {
    return { x: 0U, y: 0U, width, height, }
  }
  let mut best_height = 0xFFFFFFFFU
  let mut best_width = best_height
  let mut chosen = -1
  let mut region_x = 0U
  let mut region_y = 0U
  for i in 0..<self.nodes.length() {
    match self.fit(i, width, height) {
      None => ()
      Some(y) => {
        let node = self.nodes[i]
        if y + height < best_height ||
          (
            y + height == best_height &&
            node.width > 0U &&
            node.width < best_width
          ) {
          chosen = i
          best_width = node.width
          best_height = y + height
          region_x = node.x
          region_y = y
        }
      }
    }
  }
  if chosen < 0 {
    raise AtlasFull
  }
  let best_idx = chosen
  self.nodes.insert(best_idx, { x: region_x, y: region_y + height, width, })
  let i = best_idx + 1
  while i < self.nodes.length() {
    let node = self.nodes[i]
    let prev = self.nodes[i - 1]
    if node.x < prev.x + prev.width {
      let shrink = prev.x + prev.width - node.x
      node.x += shrink
      node.width = saturating_sub_uint(node.width, shrink)
      if node.width == 0U {
        ignore(self.nodes.remove(i))
        continue
      }
    }
    break
  }
  self.merge()
  { x: region_x, y: region_y, width, height, }
}

///|
fn Atlas::fit(
  self : Atlas,
  idx : Int32,
  width : UInt32,
  height : UInt32,
) -> UInt32? {
  let node = self.nodes[idx]
  if node.x + width > self.size - 1U {
    return None
  }
  let mut y = node.y
  let mut i = idx
  let mut width_left = width
  while width_left > 0U {
    let n = self.nodes[i]
    if n.y > y {
      y = n.y
    }
    if y + height > self.size - 1U {
      return None
    }
    width_left = saturating_sub_uint(width_left, n.width)
    i += 1
  }
  Some(y)
}

///|
fn Atlas::merge(self : Atlas) -> Unit {
  let mut i = 0
  while i < self.nodes.length() - 1 {
    let node = self.nodes[i]
    let next = self.nodes[i + 1]
    if node.y == next.y {
      node.width += next.width
      ignore(self.nodes.remove(i + 1))
      continue
    }
    i += 1
  }
}

///|
pub fn Atlas::set(
  self : Atlas,
  reg : AtlasRegion,
  data : ArrayView[Byte],
) -> Unit raise AtlasError {
  self.validate_region(reg)
  let depth = self.format.depth().to_uint()
  let row_len = (reg.width * depth).reinterpret_as_int()
  for i in 0..<reg.height.reinterpret_as_int() {
    let row = i.reinterpret_as_uint()
    let tex_offset = (((reg.y + row) * self.size + reg.x) * depth).reinterpret_as_int()
    let data_offset = row.reinterpret_as_int() * row_len
    for j in 0..<row_len {
      self.data[tex_offset + j] = data[data_offset + j]
    }
  }
  self.modified += 1U
}

///|
pub fn Atlas::set_from_larger(
  self : Atlas,
  reg : AtlasRegion,
  src : ArrayView[Byte],
  src_width~ : UInt32,
  src_x~ : UInt32,
  src_y~ : UInt32,
) -> Unit raise AtlasError {
  self.validate_region(reg)
  let depth = self.format.depth().to_uint()
  let row_len = (reg.width * depth).reinterpret_as_int()
  for i in 0..<reg.height.reinterpret_as_int() {
    let row = i.reinterpret_as_uint()
    let tex_offset = (((reg.y + row) * self.size + reg.x) * depth).reinterpret_as_int()
    let src_offset = (((src_y + row) * src_width + src_x) * depth).reinterpret_as_int()
    for j in 0..<row_len {
      self.data[tex_offset + j] = src[src_offset + j]
    }
  }
  self.modified += 1U
}

///|
pub fn Atlas::grow(self : Atlas, size_new : UInt32) -> Unit raise AtlasError {
  guard size_new >= self.size else {
    raise CannotShrink(current=self.size, requested=size_new)
  }
  if size_new == self.size {
    return
  }
  let depth = self.format.depth().to_uint()
  let data_new = Array::make(
    (size_new * size_new * depth).reinterpret_as_int(),
    b'\x00',
  )
  let data_old = self.data
  let size_old = self.size
  self.data = data_new
  self.size = size_new
  self.set(
    { x: 0U, y: 1U, width: size_old, height: size_old - 2U, },
    data_old.exact_view(start=(size_old * depth).reinterpret_as_int()),
  )
  self.nodes.push({ x: size_old - 1U, y: 1U, width: size_new - size_old, })
  self.modified += 1U
  self.resized += 1U
}

///|
pub fn Atlas::clear(self : Atlas) -> Unit {
  self.modified += 1U
  self.data.fill(b'\x00')
  self.nodes.clear()
  self.nodes.push({ x: 1U, y: 1U, width: self.size - 2U, })
}

///|
fn saturating_sub_uint(left : UInt32, right : UInt32) -> UInt32 {
  if left > right {
    left - right
  } else {
    0U
  }
}

///|
fn Atlas::validate_region(
  self : Atlas,
  reg : AtlasRegion,
) -> Unit raise AtlasError {
  let max = self.size - 1U
  guard reg.x < max &&
    reg.x + reg.width <= max &&
    reg.y < max &&
    reg.y + reg.height <= max else {
    raise RegionOutOfBounds
  }
}
