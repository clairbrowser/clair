# Design

## Context

`ImportFlow.ExtensionRow` defaulted `isTicked` to false, and `showExtensions()` rebuilt the rows from the ticked profiles' extensions, keeping only the ids already ticked.

## Decisions

### D1. Rows start ticked, and keep what the user set
`ExtensionRow.isTicked` defaults to true. `ImportFlow` keeps the user's ticks by extension ID, apart from the rows, from when the source's profiles show until another source is chosen. `showExtensions()` builds the rows from them, ticking an extension the user hasn't touched, so Back and Continue don't undo an untick, even one whose extension left the step while its profile was unticked, and an extension a newly ticked profile brings starts ticked.

*Alternative:* tick every row each time the step shows. Rejected: Back would undo the user's choices.

## Risks / Trade-offs

- [An import installs more by default, each from the store] → it takes longer when the source has many extensions; the step still lets the user untick them, and the summary counts what came over.
