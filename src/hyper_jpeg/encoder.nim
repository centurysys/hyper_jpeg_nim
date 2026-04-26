# ==============================================================================
# High-level unified JPEG encoder
# ==============================================================================

import std/strformat
import results

import v4l2_jpeg as v4l2
import libturbojpeg_nim as turbo
import libyuv_nim as yuv

import ./errors
import ./types

# ==============================================================================
# Public types
# ==============================================================================

type
  JpegEncoder* = ref object
    width*: int
    height*: int
    backend*: JpegBackendKind
    quality*: int
    v4l2Enc: v4l2.JpegEncoder
  V4l2InputPath* = enum
    vipDirectMmap
    vipTempNv12Copy

# ==============================================================================
# Helpers
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc `$`(err: v4l2.VJE): string =
  if err.isNil:
    result = "unknown V4L2 JPEG error"
  else:
    result = err.msg

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc validateQuality(quality: int): HJ[void] =
  if quality < 1 or quality > 100:
    return err(makeInvalidArgumentError(
      "JPEG quality must be in range 1..100",
      "validateQuality"
    ))

  result = ok()

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc validateSize(width, height: int): HJ[void] =
  if width <= 0:
    return err(makeInvalidArgumentError(
      "width must be greater than zero",
      "validateSize"
    ))

  if height <= 0:
    return err(makeInvalidArgumentError(
      "height must be greater than zero",
      "validateSize"
    ))

  result = ok()

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc validateImageForEncoder(
    enc: JpegEncoder;
    image: RawImageView
): HJ[void] =
  if enc.isNil:
    return err(makeInvalidArgumentError(
      "encoder is nil",
      "validateImageForEncoder"
    ))

  if image.width != enc.width or image.height != enc.height:
    return err(makeInvalidArgumentError(
      &"image size mismatch: expected {enc.width}x{enc.height}, " &
      &"got {image.width}x{image.height}",
      "validateImageForEncoder"
    ))

  if image.data.isNil:
    return err(makeInvalidArgumentError(
      "image data is nil",
      "validateImageForEncoder"
    ))

  if image.stride <= 0:
    return err(makeInvalidArgumentError(
      "image stride must be greater than zero",
      "validateImageForEncoder"
    ))

  case image.format
  of pfRgbx, pfRgba:
    if image.stride < image.width * 4:
      return err(makeInvalidArgumentError(
        "RGBA/RGBX stride is smaller than width * 4",
        "validateImageForEncoder"
      ))
  of pfRgb24:
    if image.stride < image.width * 3:
      return err(makeInvalidArgumentError(
        "RGB24 stride is smaller than width * 3",
        "validateImageForEncoder"
      ))
  of pfNv12:
    if image.stride < image.width:
      return err(makeInvalidArgumentError(
        "NV12 stride is smaller than width",
        "validateImageForEncoder"
      ))

  result = ok()

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc chooseBackend(
    width, height: int;
    backend: JpegBackendKind;
    quality: int
): HJ[tuple[kind: JpegBackendKind, v4l2Enc: v4l2.JpegEncoder]] =
  case backend
  of jbTurboJpeg:
    result = ok((kind: jbTurboJpeg, v4l2Enc: nil))

  of jbV4l2:
    let openResult = v4l2.JpegEncoder.open(
      uint32(width),
      uint32(height),
      quality = quality
    )
    if openResult.isErr:
      return err(makeV4l2Error(
        $(openResult.error),
        "chooseBackend"
      ))

    result = ok((kind: jbV4l2, v4l2Enc: openResult.get()))

  of jbAuto:
    let openResult = v4l2.JpegEncoder.open(
      uint32(width),
      uint32(height),
      quality = quality
    )

    if openResult.isOk:
      return ok((kind: jbV4l2, v4l2Enc: openResult.get()))

    result = ok((kind: jbTurboJpeg, v4l2Enc: nil))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toTurboRawRgbxBuffer(image: RawImageView): HJ[turbo.RawRgbxBuffer] =
  if image.format notin {pfRgbx, pfRgba}:
    return err(makeUnsupportedFormatError(
      "TurboJPEG backend currently supports only RGBX/RGBA input",
      "toTurboRawRgbxBuffer"
    ))

  result = ok(turbo.RawRgbxBuffer(
    width: image.width,
    height: image.height,
    stride: image.stride,
    data: cast[ptr uint8](image.data)
  ))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toV4l2Nm12View(image: RawImageView): HJ[v4l2.Nm12ImageView] =
  if image.format != pfNv12:
    return err(makeUnsupportedFormatError(
      "image format is not NV12",
      "toV4l2Nm12View"
    ))

  let ySize = image.stride * image.height
  let uvData = cast[pointer](cast[uint](image.data) + uint(ySize))

  result = ok(v4l2.Nm12ImageView(
    width: uint32(image.width),
    height: uint32(image.height),
    strideY: uint32(image.stride),
    strideUV: uint32(image.stride),
    yData: image.data,
    uvData: uvData
  ))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toYuvRgbaView(image: RawImageView): HJ[yuv.RgbaView] =
  if image.format notin {pfRgbx, pfRgba}:
    return err(makeUnsupportedFormatError(
      "image format is not RGBX/RGBA",
      "toYuvRgbaView"
    ))

  result = ok(yuv.RgbaView(
    width: image.width,
    height: image.height,
    stride: image.stride,
    data: cast[ptr uint8](image.data)
  ))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc toYuvNv12View(view: v4l2.Nm12ImageView): yuv.Nv12View =
  result = yuv.Nv12View(
    width: int(view.width),
    height: int(view.height),
    strideY: int(view.strideY),
    strideUV: int(view.strideUV),
    y: cast[ptr uint8](view.yData),
    uv: cast[ptr uint8](view.uvData)
  )

# ==============================================================================
# Opening / closing
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc open*(
    _: type JpegEncoder;
    width, height: int;
    backend = jbAuto;
    quality = 90
): HJ[JpegEncoder] =
  let sizeCheck = validateSize(width, height)
  if sizeCheck.isErr:
    return err(sizeCheck.error)

  let qualityCheck = validateQuality(quality)
  if qualityCheck.isErr:
    return err(qualityCheck.error)

  let selected = chooseBackend(width, height, backend, quality)
  if selected.isErr:
    return err(selected.error)

  result = ok(JpegEncoder(
    width: width,
    height: height,
    backend: selected.get().kind,
    quality: quality,
    v4l2Enc: selected.get().v4l2Enc
  ))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc close*(enc: var JpegEncoder): HJ[void] =
  if enc.isNil:
    return ok()

  if enc.v4l2Enc != nil:
    var v = enc.v4l2Enc
    let closeResult = v.close()
    enc.v4l2Enc = nil

    if closeResult.isErr:
      return err(makeV4l2Error(
        $closeResult.error,
        "close"
      ))

  enc = nil
  result = ok()

# ==============================================================================
# Encoding backends
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeTurboJpeg(
    enc: JpegEncoder;
    image: RawImageView;
    quality: int
): HJ[seq[uint8]] =
  let raw = toTurboRawRgbxBuffer(image)
  if raw.isErr:
    return err(raw.error)

  let jpeg = turbo.encodeJpeg(raw.get(), quality = quality)
  if jpeg.isErr:
    return err(makeTurboJpegError(
      $jpeg.error,
      "encodeTurboJpeg"
    ))

  result = ok(jpeg.get())

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeV4l2Nv12(
    enc: JpegEncoder;
    image: RawImageView;
    quality: int
): HJ[seq[uint8]] =
  let src = toV4l2Nm12View(image)
  if src.isErr:
    return err(src.error)

  let jpeg = enc.v4l2Enc.encode(src.get(), quality = quality)
  if jpeg.isErr:
    return err(makeV4l2Error(
      $jpeg.error,
      "encodeV4l2Nv12"
    ))

  result = ok(jpeg.get())

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeV4l2RgbaZeroCopy(
    enc: JpegEncoder;
    image: RawImageView;
    quality: int
): HJ[seq[uint8]] =
  let src = toYuvRgbaView(image)
  if src.isErr:
    return err(src.error)

  let jpeg = enc.v4l2Enc.withInputView(
    proc(dstView: v4l2.Nm12ImageView): v4l2.JpegResult[void] =
      let dst = toYuvNv12View(dstView)
      let conv = yuv.toNv12Into(src.get(), dst)
      if conv.isErr:
        return v4l2.err(v4l2.makeError($conv.error))

      result = v4l2.ok()
    ,
    quality = quality
  )

  if jpeg.isErr:
    return err(makeV4l2Error(
      $jpeg.error,
      "encodeV4l2RgbaZeroCopy"
    ))

  result = ok(jpeg.get())

# ==============================================================================
# Public encoding API
# ==============================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encode*(
    enc: JpegEncoder;
    image: RawImageView;
    quality: int = -1
): HJ[seq[uint8]] =
  let imageCheck = validateImageForEncoder(enc, image)
  if imageCheck.isErr:
    return err(imageCheck.error)

  let q =
    if quality >= 0:
      quality
    else:
      enc.quality

  let qualityCheck = validateQuality(q)
  if qualityCheck.isErr:
    return err(qualityCheck.error)

  case enc.backend
  of jbV4l2:
    case image.format
    of pfNv12:
      result = enc.encodeV4l2Nv12(image, q)
    of pfRgbx, pfRgba:
      result = enc.encodeV4l2RgbaZeroCopy(image, q)
    of pfRgb24:
      result = err(makeUnsupportedFormatError(
        "RGB24 input is not supported by V4L2 backend yet",
        "encode"
      ))

  of jbTurboJpeg:
    result = enc.encodeTurboJpeg(image, q)

  of jbAuto:
    result = err(makeInternalError(
      "encoder backend must not remain jbAuto after open",
      "encode"
    ))

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeRgba*(
    enc: JpegEncoder;
    data: pointer;
    width, height, stride: int;
    quality: int = -1
): HJ[seq[uint8]] =
  let image = RawImageView(
    width: width,
    height: height,
    stride: stride,
    format: pfRgba,
    data: data
  )

  result = enc.encode(image, quality = quality)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeRgbx*(
    enc: JpegEncoder;
    data: pointer;
    width, height, stride: int;
    quality: int = -1
): HJ[seq[uint8]] =
  let image = RawImageView(
    width: width,
    height: height,
    stride: stride,
    format: pfRgbx,
    data: data
  )

  result = enc.encode(image, quality = quality)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeNv12*(
    enc: JpegEncoder;
    data: pointer;
    width, height, stride: int;
    quality: int = -1
): HJ[seq[uint8]] =
  let image = RawImageView(
    width: width,
    height: height,
    stride: stride,
    format: pfNv12,
    data: data
  )

  result = enc.encode(image, quality = quality)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc encodeRgbaV4l2ForBenchmark*(
    enc: JpegEncoder;
    image: RawImageView;
    inputPath: V4l2InputPath;
    quality: int = -1
): HJ[seq[uint8]] =
  let imageCheck = validateImageForEncoder(enc, image)
  if imageCheck.isErr:
    return err(imageCheck.error)

  if enc.backend != jbV4l2:
    return err(makeBackendUnavailableError(
      "encodeRgbaV4l2ForBenchmark requires V4L2 backend",
      "encodeRgbaV4l2ForBenchmark"
    ))

  if not (image.format == pfRgba or image.format == pfRgbx):
    return err(makeUnsupportedFormatError(
      "benchmark input must be RGBA/RGBX",
      "encodeRgbaV4l2ForBenchmark"
    ))

  let q =
    if quality >= 0:
      quality
    else:
      enc.quality

  let qualityCheck = validateQuality(q)
  if qualityCheck.isErr:
    return err(qualityCheck.error)

  case inputPath
  of vipDirectMmap:
    result = enc.encodeV4l2RgbaZeroCopy(image, q)

  of vipTempNv12Copy:
    var nv12 = newSeq[uint8](enc.width * enc.height * 3 div 2)

    let src = toYuvRgbaView(image)
    if src.isErr:
      return err(src.error)

    let dst = yuv.Nv12View(
      width: enc.width,
      height: enc.height,
      strideY: enc.width,
      strideUV: enc.width,
      y: cast[ptr uint8](addr nv12[0]),
      uv: cast[ptr uint8](addr nv12[enc.width * enc.height])
    )

    let conv = yuv.toNv12Into(src.get(), dst)
    if conv.isErr:
      return err(makeLibyuvError(
        $conv.error,
        "encodeRgbaV4l2ForBenchmark"
      ))

    let nv12Image = RawImageView(
      width: enc.width,
      height: enc.height,
      stride: enc.width,
      format: pfNv12,
      data: cast[pointer](addr nv12[0])
    )

    result = enc.encodeV4l2Nv12(nv12Image, q)
