# Transcription Tool

A PowerShell wrapper for transcribing YouTube videos using Azure Speech Services. Downloads audio from YouTube, optimizes it for transcription, and generates SRT subtitle files.

## Features

- **YouTube Audio Extraction** - Downloads audio from YouTube videos using yt-dlp
- **Audio Optimization** - Converts audio to 16kHz mono WAV format for optimal speech recognition
- **Automatic Chunking** - Splits long videos (>2 hours) into 1-hour chunks for processing
- **Azure Speech Integration** - Uses Azure Speech CLI (spx) for fast transcription
- **SRT Output** - Generates standard SRT subtitle files with accurate timestamps
- **Chunk Merging** - Automatically merges chunked transcripts with adjusted timestamps

## Prerequisites

| Tool | Purpose | Installation |
|------|---------|--------------|
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | YouTube audio download | `winget install yt-dlp` |
| [ffmpeg](https://ffmpeg.org/) | Audio conversion | `winget install ffmpeg` |
| [Azure Speech CLI](https://learn.microsoft.com/en-us/azure/ai-services/speech-service/spx-overview) | Transcription | `dotnet tool install -g Microsoft.CognitiveServices.Speech.CLI` |

You'll also need an Azure Speech Services resource configured with the `spx` CLI.

## Usage

### Basic Usage

```powershell
.\Invoke-YouTubeTranscription.ps1 -YouTubeUrl "https://www.youtube.com/watch?v=VIDEO_ID"
```

### With Custom Output Path

```powershell
.\Invoke-YouTubeTranscription.ps1 `
    -YouTubeUrl "https://www.youtube.com/watch?v=VIDEO_ID" `
    -OutputPath ".\data\MyVideo"
```

### Parameters

| Parameter | Description | Default |
|-----------|-------------|---------|
| `-YouTubeUrl` | YouTube video URL (required) | - |
| `-OutputPath` | Output directory for files | Current directory |
| `-Language` | Transcription language code | `en-US` |
| `-ForceBatch` | Force batch transcription mode | `$false` |
| `-KeepIntermediateFiles` | Keep WAV chunks after processing | `$false` |

### Merging SRT Files Manually

If you need to merge SRT chunk files manually:

```powershell
.\Merge-SrtFiles.ps1 `
    -ChunkFolder ".\data\MyVideo\chunks" `
    -OutputFile ".\data\MyVideo\transcript.srt" `
    -ChunkDurationSeconds 3600
```

## Output Structure

```
data/
└── VideoName/
    ├── source_audio.wav      # Original downloaded audio (gitignored)
    ├── audio_optimized.wav   # 16kHz mono audio (gitignored)
    ├── transcript.srt        # Final merged transcript
    └── chunks/               # Intermediate chunks (gitignored)
        ├── chunk_000.wav
        ├── chunk_000.srt
        ├── chunk_001.wav
        ├── chunk_001.srt
        └── ...
```

## Transcription Limits

Azure Speech fast transcription has the following limits:

- **Duration**: < 2 hours per file
- **File size**: < 300 MB

Videos exceeding these limits are automatically split into 1-hour chunks.

## Author

Greg Tate
