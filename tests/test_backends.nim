# ================================================================================
#
# test_backends.nim
#
# ================================================================================

import std/os
import results
import hyper_jpeg

# ================================================================================
#
# Test image generation
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc fillDummyRgba(buf: var seq[uint8]; width, height, stride: int) =
  for y in 0 ..< height:
    for x in 0 ..< width:
      let i = y * stride + x * 4

      # RGBA / RGBX-like dummy gradient.
      #
      # This keeps alpha/x byte opaque and produces a visible pattern.
      buf[i + 0] = uint8(x mod 256)
      buf[i + 1] = uint8(y mod 256)
      buf[i + 2] = uint8((x + y) mod 256)
      buf[i + 3] = 255'u8

# ================================================================================
#
# Backend test
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc runOne(
    backend: JpegBackendKind;
    outputPath: string;
    rgba: var seq[uint8];
    width, height, stride: int;
    quality: int
): HJ[void] =
  let enc = ?JpegEncoder.open(
    width,
    height,
    backend = backend,
    quality = quality
  )

  var e = enc

  echo "requested backend: ", backend
  echo "selected backend : ", e.backend

  let jpeg = ?e.encodeRgba(
    addr rgba[0],
    width,
    height,
    stride,
    quality = quality
  )

  writeFile(outputPath, jpeg)
  echo "encoded         : ", outputPath, " (", jpeg.len, " bytes)"

  ?e.close()
  echo ""

  result = ok()

# ================================================================================
#
# Main
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc main(): HJ[void] =
  let width = 1920
  let height = 1080
  let stride = width * 4
  let quality = 90

  var rgba = newSeq[uint8](stride * height)
  fillDummyRgba(rgba, width, height, stride)

  createDir("out")

  ?runOne(
    jbAuto,
    "out/out_auto.jpg",
    rgba,
    width,
    height,
    stride,
    quality
  )

  ?runOne(
    jbV4l2,
    "out/out_v4l2.jpg",
    rgba,
    width,
    height,
    stride,
    quality
  )

  ?runOne(
    jbTurboJpeg,
    "out/out_turbojpeg.jpg",
    rgba,
    width,
    height,
    stride,
    quality
  )

  result = ok()

discard main()
