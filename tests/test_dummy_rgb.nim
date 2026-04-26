import std/os
import results
import hyper_jpeg

proc main(): HJ[void] =
  let width = 1920
  let height = 1080
  let stride = width * 4

  var rgba = newSeq[uint8](stride * height)

  for y in 0 ..< height:
    for x in 0 ..< width:
      let i = y * stride + x * 4
      rgba[i + 0] = uint8(x mod 256)
      rgba[i + 1] = uint8(y mod 256)
      rgba[i + 2] = 128'u8
      rgba[i + 3] = 255'u8

  let enc = ?JpegEncoder.open(width, height, backend = jbAuto, quality = 90)
  var e = enc

  let jpeg = ?e.encodeRgba(
    addr rgba[0],
    width,
    height,
    stride,
    quality = 90
  )

  writeFile("out.jpg", jpeg)
  echo "encoded: ", jpeg.len, " bytes"

  ?e.close()
  result = ok()

discard main()
