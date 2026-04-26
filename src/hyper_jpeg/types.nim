# ================================================================================
#
# types.nim
#
# ================================================================================

import std/options

# ================================================================================
#
# Backend
#
# ================================================================================

type
  JpegBackendKind* = enum
    jbAuto
    jbV4l2
    jbTurboJpeg

# ================================================================================
#
# Pixel Format
#
# ================================================================================

type
  PixelFormat* = enum
    pfRgbx
    pfRgba
    pfRgb24
    pfNv12

# ================================================================================
#
# Encode Options
#
# ================================================================================

type
  EncodeOptions* = object
    quality*: int           ## 1-100 (backend依存)
    backend*: JpegBackendKind

# ================================================================================
#
# Raw Image View
#
# ================================================================================

type
  RawImageView* = object
    width*: int
    height*: int
    stride*: int
    format*: PixelFormat
    data*: pointer

# ================================================================================
#
# RGBA View (libyuv連携用)
#
# ================================================================================

type
  RgbaView* = object
    width*: int
    height*: int
    stride*: int
    data*: pointer

# ================================================================================
#
# NV12 View (libyuv / V4L2連携用)
#
# ================================================================================

type
  Nv12View* = object
    width*: int
    height*: int
    strideY*: int
    strideUV*: int
    y*: pointer
    uv*: pointer

# ================================================================================
#
# Helpers
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeEncodeOptions*(
  quality = 90,
  backend = jbAuto
): EncodeOptions =
  result = EncodeOptions(
    quality: quality,
    backend: backend
  )

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toRgbaView*(img: RawImageView): Option[RgbaView] =
  if img.format in {pfRgba, pfRgbx}:
    result = some(RgbaView(
      width: img.width,
      height: img.height,
      stride: img.stride,
      data: img.data
    ))
  else:
    result = none(RgbaView)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toNv12View*(img: RawImageView): Option[Nv12View] =
  if img.format == pfNv12:
    let ySize = img.stride * img.height
    result = some(Nv12View(
      width: img.width,
      height: img.height,
      strideY: img.stride,
      strideUV: img.stride,
      y: img.data,
      uv: cast[pointer](cast[uint](img.data) + uint(ySize))
    ))
  else:
    result = none(Nv12View)