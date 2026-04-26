# hyper_jpeg

## 概要
`hyper_jpeg` は Nim 向けの高レベルJPEGエンコードライブラリです。

以下のバックエンドを自動選択します：
- V4L2 ハードウェアエンコーダ
- TurboJPEG フォールバック

ユーザーはバックエンドを意識する必要がありません。

## 特徴
- 統一されたAPI
- バックエンド自動選択
- V4L2向けゼロコピー対応（RGBA→NV12をMMAP領域へ直接書き込み）
- TurboJPEGフォールバック
- Resultベースエラーハンドリング（例外未使用）

## パフォーマンス例

測定環境:
- TI AM67A
- Cortex-A53 1.4GHz x4
- CPUのみ（GPU未使用）

1920x1080 RGBA入力時：

- ゼロコピー: 約10.8 ms
- コピーあり: 約13.9 ms
- 約22%高速化
- 出力JPEGは完全一致

## 使用例

```nim
import hyper_jpeg

let enc = ?JpegEncoder.open(1920, 1080)

let jpeg = ?enc.encodeRgba(
  dataPtr,
  1920,
  1080,
  stride,
  quality = 90
)

?enc.close()
```

## バックエンド

| Backend | 内容 |
|--------|------|
| V4L2   | ハードウェアJPEGエンコード |
| TurboJPEG | ソフトウェアフォールバック |

## 依存ライブラリ
- libyuv_nim
- v4l2_jpeg
- libturbojpeg_nim
- results

## ライセンス
MIT License
