# SPEC: WF-008 — Project Recovery
**Version:** 0.1
**Date:** 2026-03-31
**Status:** Draft
**Workflow doc:** HANDOFF.md §5.2

---

## What This Builds
The project state recovery system that ensures consistent project state on app relaunch, handles interrupted recordings, partial exports, and CoreData consistency.

## Layer
Data

## Dependencies (must be merged before this task starts)
- [ ] WF-002 (Take records in CoreData)
- [ ] WF-004 (EditGraph state)

## Public API Surface
```swift
public class ProjectStore {
    public func loadProject(id: String) async throws -> Project
    public func saveProject(_ project: Project) async throws
    public func recoverInconsistentState(projectId: String) async throws -> RecoveryReport
}

public struct RecoveryReport {
    public let recoveredTakes: Int
    public let orphanedFiles: [URL]
    public let stateBeforeRecovery: ProjectState
    public let stateAfterRecovery: ProjectState
}
```

## Input Contract
CoreData project and take entities

## Output Contract
Consistent project state (all references valid, no orphaned files)

## Acceptance Criteria
- [ ] AC-1: App relaunch after force-quit during recording recovers to last consistent state
- [ ] AC-2: Orphaned video files are detected and reported (not auto-deleted)
- [ ] AC-3: Interrupted export is detected and partial file is cleaned up
- [ ] AC-4: CoreData migration handles schema changes gracefully

## Failure Modes
- CoreData store corrupted → attempt lightweight migration, then full rebuild from files
- Referenced clip file missing → mark take as unavailable, do not crash

## Privacy Constraints
- Recovery logs contain no audio/video content, only metadata
- No recovery data transmitted off device

## Notes / Assumptions
- Recovery is best-effort — some data loss may occur after crashes
- Project state FSM: draft → recording → editing → exporting → complete
