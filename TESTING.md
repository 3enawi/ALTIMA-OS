# TESTING.md — Testing Strategy

## Automated Unit Tests (`ALTIMAOSTests`)
- `ConnectionStateMachineTests`: valid/invalid transitions, bounded history, exponential backoff.
- `AltimaLinkProtocolTests`: framing round-trip, partial chunk reassembly, multi-frame stream, oversized frame rejection, JSON Codable payloads.
- `CoordinateMapperTests`: landscape 4:3, letterboxed 16:9-in-4:3, pillarboxed, edge points, out-of-bounds rejection.
- `SRTSubtitleParserTests`: UTF-8 SRT, VTT headers, Windows-1256 Arabic encoding fallback, binary-search lookup with positive/negative sync offset.
- `EpisodeGrouperTests`: `S01E02`, `1x02`, Arabic `الحلقة 5`, movie fallback, next/previous episode sorting.
- `LogRedactorTests`: bearer tokens, API keys, emails, passwords, optional IPv4 masking.

## Local Windows Validation
Run `Scripts/validate_repo.ps1` to verify:
- All required docs and source paths in `project.yml` exist.
- Balanced braces/parentheses across Swift files.
- Valid PNG icon headers & dimensions.
- No secrets or proprietary certificate files staged.
