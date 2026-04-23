# File Converter

A native macOS app for converting between video, audio, image, document, and PDF formats. Built with SwiftUI.

## Features

- **Video/Audio**: MP4, MOV, AVI, MKV, WebM, MP3, AAC, WAV, FLAC, OGG, Opus, and more (via FFmpeg)
- **Images**: PNG, JPG, WebP, TIFF, HEIC, HEIF, AVIF, BMP, GIF (via ImageMagick)
- **PDF**: Convert PDFs to images or text, convert images to PDF
- **Documents**: DOCX, DOC, ODT, RTF, TXT, HTML, EPUB (via textutil and LibreOffice)
- **Spreadsheets / Presentations**: XLSX, ODS, CSV, PPTX, ODP (via LibreOffice)
- Drag-and-drop, batch conversion, real-time progress, and per-format quality settings

## Requirements

- macOS 13.0+
- [Homebrew](https://brew.sh)
- `brew install ffmpeg imagemagick ghostscript`
- Optional: `brew install --cask libreoffice` (for office document conversions)

## Build

```bash
swift build -c release
```

The compiled binary lives at `.build/release/FileConverter`. To install as a `.app` bundle, copy the binary into `File Converter.app/Contents/MacOS/`.
