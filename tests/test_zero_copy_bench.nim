# ================================================================================
#
# test_zero_copy_bench.nim
#
# Benchmarks:
#
#   direct:
#     RGBA -> libyuv -> V4L2 MMAP buffer -> HW JPEG
#
#   copy:
#     RGBA -> libyuv -> temporary NV12 buffer -> copy into V4L2 MMAP -> HW JPEG
#
# This test intentionally compares only output size and elapsed time.
#
# ================================================================================

import std/monotimes
import std/os
import std/strutils
import std/times
import results
import hyper_jpeg
import hyper_jpeg/encoder

# ================================================================================
#
# Config
#
# ================================================================================

const
  Width = 1920
  Height = 1080
  Quality = 90
  WarmupCount = 5
  Iterations = 100

# ================================================================================
#
# Benchmark types
#
# ================================================================================

type
  BenchStats = object
    minUs: int64
    maxUs: int64
    avgUs: float
    totalUs: int64

  BenchResult = object
    sizes: seq[int]
    times: seq[int64]
    firstJpeg: seq[uint8]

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

      buf[i + 0] = uint8(x mod 256)
      buf[i + 1] = uint8(y mod 256)
      buf[i + 2] = uint8((x + y) mod 256)
      buf[i + 3] = 255'u8

# ================================================================================
#
# Time helpers
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc elapsedUs(startTime, endTime: MonoTime): int64 =
  result = inMicroseconds(endTime - startTime)

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc calcStats(samples: seq[int64]): BenchStats =
  var total: int64 = 0

  for v in samples:
    total += v

  result = BenchStats(
    minUs: samples.min(),
    maxUs: samples.max(),
    avgUs: float(total) / float(samples.len),
    totalUs: total
  )

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc isSameSize(sizes: seq[int]): bool =
  if sizes.len == 0:
    return false

  result = true
  for size in sizes:
    if size != sizes[0]:
      result = false
      break

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc printStats(name: string; resultData: BenchResult) =
  let stats = calcStats(resultData.times)

  echo "== ", name, " =="
  echo "iterations      : ", resultData.times.len
  echo "same size       : ", isSameSize(resultData.sizes)
  echo "first size      : ", resultData.sizes[0], " bytes"
  echo "min             : ", stats.minUs, " us"
  echo "avg             : ", formatFloat(stats.avgUs, ffDecimal, 1), " us"
  echo "max             : ", stats.maxUs, " us"
  echo "total           : ", stats.totalUs, " us"
  echo ""

# ================================================================================
#
# Image view helper
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc makeRawRgbaView(data: var seq[uint8]; width, height, stride: int): RawImageView =
  result = RawImageView(
    width: width,
    height: height,
    stride: stride,
    format: pfRgba,
    data: cast[pointer](addr data[0])
  )

# ================================================================================
#
# Benchmark runner
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc benchPath(
    enc: JpegEncoder;
    image: RawImageView;
    inputPath: V4l2InputPath;
    quality: int
): HJ[BenchResult] =
  var sizes: seq[int] = @[]
  var times: seq[int64] = @[]
  var firstJpeg: seq[uint8] = @[]

  for i in 0 ..< (WarmupCount + Iterations):
    let t0 = getMonoTime()
    let jpeg = ?enc.encodeRgbaV4l2ForBenchmark(
      image,
      inputPath,
      quality = quality
    )
    let t1 = getMonoTime()

    if i >= WarmupCount:
      if firstJpeg.len == 0:
        firstJpeg = jpeg

      sizes.add(jpeg.len)
      times.add(elapsedUs(t0, t1))

  result = ok(BenchResult(
    sizes: sizes,
    times: times,
    firstJpeg: firstJpeg
  ))

# ================================================================================
#
# Main
#
# ================================================================================

# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
proc main(): HJ[void] =
  let stride = Width * 4

  var rgba = newSeq[uint8](stride * Height)
  fillDummyRgba(rgba, Width, Height, stride)

  let image = makeRawRgbaView(rgba, Width, Height, stride)

  let enc = ?JpegEncoder.open(
    Width,
    Height,
    backend = jbV4l2,
    quality = Quality
  )

  var e = enc

  echo "backend         : ", e.backend
  echo "size            : ", Width, "x", Height
  echo "quality         : ", Quality
  echo "warmup          : ", WarmupCount
  echo "iterations      : ", Iterations
  echo ""

  let direct = ?benchPath(e, image, vipDirectMmap, Quality)
  let copy = ?benchPath(e, image, vipTempNv12Copy, Quality)

  printStats("direct mmap", direct)
  printStats("temp nv12 + copy", copy)

  echo "== compare =="
  echo "direct first size: ", direct.firstJpeg.len, " bytes"
  echo "copy first size  : ", copy.firstJpeg.len, " bytes"
  echo "same first size  : ", direct.firstJpeg.len == copy.firstJpeg.len
  echo "same first bytes : ", direct.firstJpeg == copy.firstJpeg
  echo ""

  createDir("out")
  writeFile("out/zero_copy_direct.jpg", direct.firstJpeg)
  writeFile("out/zero_copy_copy.jpg", copy.firstJpeg)

  echo "wrote           : out/zero_copy_direct.jpg"
  echo "wrote           : out/zero_copy_copy.jpg"

  ?e.close()

  result = ok()

discard main()
