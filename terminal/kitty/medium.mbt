///|
/// External Kitty graphics transmission medium loaded by the host outside the
/// VT byte stream (`t=f`, `t=t`, or `t=s`).
#derive(Eq, Debug)
pub(all) enum Medium {
  File
  TemporaryFile
  SharedMemory
}

///|
/// Declares which external Kitty graphics transmission mediums the host will
/// fulfill when driving a Sans-IO stream.
#derive(Eq, Debug)
struct MediumSupport {
  file : Bool
  temporary_file : Bool
  shared_memory : Bool
}

///|
pub fn MediumSupport::none() -> MediumSupport {
  { file: false, temporary_file: false, shared_memory: false, }
}

///|
pub fn MediumSupport::all() -> MediumSupport {
  { file: true, temporary_file: true, shared_memory: true, }
}

///|
pub fn MediumSupport::new(
  file~ : Bool = false,
  temporary_file~ : Bool = false,
  shared_memory~ : Bool = false,
) -> MediumSupport {
  { file, temporary_file, shared_memory, }
}

///|
pub fn MediumSupport::file(self : MediumSupport) -> Bool {
  self.file
}

///|
pub fn MediumSupport::temporary_file(self : MediumSupport) -> Bool {
  self.temporary_file
}

///|
pub fn MediumSupport::shared_memory(self : MediumSupport) -> Bool {
  self.shared_memory
}

///|
fn MediumSupport::supports(self : MediumSupport, medium : Medium) -> Bool {
  match medium {
    File => self.file
    TemporaryFile => self.temporary_file
    SharedMemory => self.shared_memory
  }
}

///|
/// Host read request emitted when a Kitty graphics command uses an external
/// transmission medium (`t=f`, `t=t`, or `t=s`).
///
/// Host contract by medium:
/// - `File` (`t=f`): read regular file bytes without deleting the file.
/// - `TemporaryFile` (`t=t`): read regular temporary file bytes and unlink the
///   file once read if it passes Kitty protocol path safety checks (known
///   temporary directory, name containing `tty-graphics-protocol`, non-symlink
///   regular file).
/// - `SharedMemory` (`t=s`): open the POSIX shared memory object, read its
///   bytes, and `shm_unlink` it.
///
/// The host must start reading at `offset()` bytes:
/// - When `size() > 0`: read **exactly** `size()` bytes (failing with
///   `MediumError::InvalidData` if fewer bytes are available). For uncompressed
///   `SharedMemory` (`t=s`) without an explicit `S` parameter, `size()` is
///   pre-populated with the expected pixel byte count so trailing shared-memory
///   padding is ignored.
/// - When `size() == 0`: read until EOF, failing with `MediumError::TooLarge`
///   if the payload would exceed `max_bytes()`.
#derive(Eq, Debug)
struct MediumRequest {
  medium : Medium
  path : Bytes
  offset : UInt32
  size : UInt32
  max_bytes : UInt32
}

///|
pub fn MediumRequest::medium(self : MediumRequest) -> Medium {
  self.medium
}

///|
pub fn MediumRequest::path(self : MediumRequest) -> Bytes {
  self.path
}

///|
pub fn MediumRequest::offset(self : MediumRequest) -> UInt32 {
  self.offset
}

///|
pub fn MediumRequest::size(self : MediumRequest) -> UInt32 {
  self.size
}

///|
pub fn MediumRequest::max_bytes(self : MediumRequest) -> UInt32 {
  self.max_bytes
}

///|
/// Failure reason reported by a host when fulfilling a `MediumRequest`.
#derive(Eq, Debug)
pub(all) enum MediumError {
  NotFound
  PermissionDenied
  TooLarge
  InvalidData
  IoError
  Unsupported
}

///|
/// Suspended external Kitty graphics command awaiting host payload bytes.
struct PendingMedium {
  kind : PendingKittyKind
  transmission : KittyImageTransmission
  quiet : KittyGraphicsQuiet
  request : MediumRequest
}

///|
pub fn PendingMedium::request(self : PendingMedium) -> MediumRequest {
  self.request
}

///|
/// Outcome of executing one Kitty graphics command in Sans-IO mode.
pub(all) enum ExecStep {
  Done(ExecResult)
  NeedMedium(PendingMedium)
}

///|
fn external_medium(medium : KittyImageMedium) -> Medium? {
  match medium {
    Direct => None
    File => Some(File)
    TemporaryFile => Some(TemporaryFile)
    SharedMemory => Some(SharedMemory)
  }
}

///|
fn validate_medium_path(path : Bytes) -> Bool {
  if path.length() == 0 {
    return false
  }
  for byte in path {
    if byte == b'\x00' {
      return false
    }
  }
  true
}

///|
fn medium_error_message(medium : Medium, error : MediumError) -> Bytes {
  match error {
    NotFound =>
      match medium {
        SharedMemory => b"ENOENT: shared memory object not found"
        File | TemporaryFile => b"ENOENT: file not found"
      }
    PermissionDenied => b"EACCES: permission denied"
    TooLarge => b"EFBIG: image data too large"
    InvalidData => b"EINVAL: invalid data"
    IoError => b"EIO: failed to read medium"
    Unsupported => b"EINVAL: unsupported medium"
  }
}
