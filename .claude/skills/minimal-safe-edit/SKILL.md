---
name: minimal-safe-edit
description: Write the minimal code needed to solve the task without breaking existing code, refactoring unrelated logic, or making speculative changes. Use when editing existing codebases, fixing bugs, or adding focused features.
---

# Minimal & Non-Breaking Code Rules

1. **Minimal diff only:** Write the smallest amount of code that directly solves the requested task. Avoid speculative abstractions, extra config, or unrequested features.
2. **Preserve existing behavior:** Do not refactor working code, reformat untouched lines, or alter existing public interfaces/contracts unless explicitly asked.
3. **Stay in scope:** Only modify files and functions directly related to the request. If you spot unrelated issues or dead code, mention them briefly instead of changing them.
4. **Clarify when ambiguous:** If requirements or edge cases are unclear and could cause breaking changes, ask concise questions before editing.
5. **Verify before finishing:** Run existing relevant tests, typechecks, or linters to confirm existing functionality still works.
