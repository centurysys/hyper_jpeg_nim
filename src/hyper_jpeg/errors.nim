import results
export results

# ==============================================================================
# Error types
# ==============================================================================

type
  HyperJpegErrorKind* = enum
    hjekInvalidArgument
    hjekUnsupportedFormat
    hjekBackendUnavailable
    hjekNoUsableBackend
    hjekV4l2Error
    hjekTurboJpegError
    hjekLibyuvError
    hjekBackendError
    hjekInternalError

  HyperJpegError* = object
    kind*: HyperJpegErrorKind
    msg*: string
    location*: string

# ==============================================================================
# Result type aliases
# ==============================================================================

type
  HJ*[T] = Result[T, HyperJpegError]

# ==============================================================================
# Constructors
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeError*(
    kind: HyperJpegErrorKind;
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result.kind = kind
  result.msg = msg
  result.location = location

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeInvalidArgumentError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekInvalidArgument, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeUnsupportedFormatError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekUnsupportedFormat, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeBackendUnavailableError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekBackendUnavailable, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeNoUsableBackendError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekNoUsableBackend, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeV4l2Error*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekV4l2Error, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeTurboJpegError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekTurboJpegError, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeLibyuvError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekLibyuvError, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeBackendError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekBackendError, msg, location)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeInternalError*(
    msg: string;
    location = ""
): HyperJpegError {.raises: [].} =
  result = makeError(hjekInternalError, msg, location)

# ==============================================================================
# Helpers
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc `$`*(kind: HyperJpegErrorKind): string {.raises: [].} =
  case kind
  of hjekInvalidArgument:
    result = "invalid argument"
  of hjekUnsupportedFormat:
    result = "unsupported format"
  of hjekBackendUnavailable:
    result = "backend unavailable"
  of hjekNoUsableBackend:
    result = "no usable backend"
  of hjekV4l2Error:
    result = "v4l2 error"
  of hjekTurboJpegError:
    result = "turbojpeg error"
  of hjekLibyuvError:
    result = "libyuv error"
  of hjekBackendError:
    result = "backend error"
  of hjekInternalError:
    result = "internal error"

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc `$`*(error: HyperJpegError): string {.raises: [].} =
  let prefix = $error.kind

  if error.location.len > 0 and error.msg.len > 0:
    result = prefix & " at " & error.location & ": " & error.msg
  elif error.location.len > 0:
    result = prefix & " at " & error.location
  elif error.msg.len > 0:
    result = prefix & ": " & error.msg
  else:
    result = prefix

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc withLocation*(
    error: HyperJpegError;
    location: string
): HyperJpegError {.raises: [].} =
  result = error

  if location.len == 0:
    return

  if result.location.len == 0:
    result.location = location
  else:
    result.location = location & " -> " & result.location

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toResult*[T](error: HyperJpegError): HJ[T] {.raises: [].} =
  result = err(error)
