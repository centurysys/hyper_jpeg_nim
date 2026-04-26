# Package

version       = "0.1.0"
author        = "Takeyoshi Kikuchi"
description   = "Unified JPEG encoder for Nim with V4L2 hardware acceleration and TurboJPEG fallback"
license       = "MIT"
srcDir        = "src"


# Dependencies

requires "nim >= 2.2.10"
requires "results >= 0.5.1"
requires "libyuv_nim >= 0.1.0"
requires "v4l2_jpeg >= 0.1.0"
requires "libturbojpeg_nim >= 0.1.0"
