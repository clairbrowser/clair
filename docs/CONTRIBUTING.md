# Contributing

How a change gets from an idea to `main`: where to work, when it needs a plan, what to run before a pull request, and how the pull request is reviewed and merged.

## Where to work

Open a new worktree for each piece of work, on its own branch from `origin/main`, and work only there, never in the main checkout. Claude Code's `EnterWorktree` puts it in `.claude/worktrees/`. Everything reaches `main` through a pull request, never a push.

## Planning: OpenSpec

The work is planned as [OpenSpec](https://openspec.dev) changes in `openspec/changes/<name>/`, each with `proposal.md`, `design.md`, `specs/` and `tasks.md`. What Clair must do today is in the capability specs, `openspec/specs/`. A finished change is deleted, not archived: only a change still being worked on is in `openspec/changes/`, and Git history keeps the rest. OpenSpec's CLI and its `openspec-*` skills are installed on each machine ([Development tools](building.md#development-tools)).

**A change is required for:**

- new features or behavior;
- breaking changes: the `ClairHost.h` contract, data formats, identifiers;
- architecture changes or new patterns;
- performance work that changes behavior;
- security changes;
- anything that takes several steps or touches several systems, such as `ClairUI` and the engine.

**No change is needed for:** bug fixes that restore specified behavior; typos, formatting and comments; non-breaking dependency updates; configuration and environment changes; tests for existing behavior; documentation fixes. Such work may still correct a spec directly where it was wrong.

How a change is carried out:

- **One pull request.** A change is proposed, implemented and deleted in one pull request, unless the author says otherwise for that change: its artifacts, the code, the ticked tasks, the delta specs synced into `openspec/specs/`, and then the change's folder deleted. Open the pull request once the work is complete, and title it for what the implementation does (`feat(native): …`).
- **Delete it when it's done.** Before the folder goes, its lasting reasons go where they belong: a document in `docs/` for a trap, a procedure or knowledge that spans files; an [ADR](adrs/README.md) for a decision that is hard to change, with the alternatives it rejected; a code comment, or a patch's header, for the reason behind one line; [Product decisions](product.md) for a product decision or a deliberate difference from Arc; the [reference notes](reference/README.md) for what was measured in Dia or Arc and a later change would need. This differs from the `openspec-archive-change` skill, which moves a change to `openspec/changes/archive/`: sync the specs, then delete the change's folder instead of running the archive step.
- **Comments give the reason.** A comment never cites a change or a design's decision numbers ("design D4", "tasks 4.2"): it gives the reason itself, or names the capability spec's requirement.
- **Read it first.** Read the change's proposal, design and specs before implementing anything: they say what the code must do. Where the code disagrees with them, fix the code. Changing what they specify needs the author's agreement first; an implementation detail in `design.md` that turned out different is corrected as the work goes and mentioned in the pull request.
- **Tasks.** Mark a task `- [x]` once its work is done and its local checks pass. Don't wait for CI or the merge queue. A task that can only be verified after the merge stays unticked, with a note of what it waits for.
- **References.** A change that copies Dia keeps its probed screenshots and measurements in its own `dia-reference/`, indexed by a README, while it's worked on; [the probe](../tests/probe/README.md) makes them. What a later change would need moves to the [reference notes](reference/README.md) before the change is deleted, with only the pictures needed to read it.

A decision that is hard to change later, or that commits the project to a tool or a practice, also gets an [ADR](adrs/README.md).

## Commits and release notes

Commits and pull request titles follow [Conventional Commits](https://www.conventionalcommits.org) (`feat:`, `fix:`, `build:`, `ci:`, `docs:`, `chore:`…), with the area as the scope: `fix(native): …`. The pull request's title becomes the squash commit's message.

A change users notice adds a Changie fragment in the same pull request (`changie new`; see [`.changes/README.md`](../.changes/README.md)). CI, refactors and documentation don't.

## Before the pull request

A pull request's own run builds and tests nothing on a Mac, so the local checks are the only ones before the merge queue, and a failure there removes the pull request from the queue. Run only what covers the change: [Before queueing a pull request](testing.md#before-queueing-a-pull-request) lists what to run for Swift, a view, a script and a runtime test.

When the work needs an engine, because it changes a patch, the overlay or `ClairHost.h`: push the branch and start `gh workflow run engine.yml -f ref=<branch>` ([Building](building.md#building-in-github-actions-the-usual-way)). Every push restarts the patch check until that key's engine is published, so build the engine first and push documentation afterwards.

## The pull request

1. **Open it** once the work is complete.
2. **Rebase and push.** After opening it, and each time before queueing it again, fetch `main`, rebase the branch onto `origin/main` and push with `git push --force-with-lease`. The branch `engine-update` is the exception: it is never rebased or force-pushed ([Updating the engine](building.md#updating-the-engine)).
3. **Get it reviewed** ([Review](#review)).
4. **Queue it** with `gh pr merge <number> --squash`: it joins `main`'s merge queue by itself once its checks pass and it's approved.
5. **Wait for it** in the background, one watcher for each pull request, so each result is reported as it happens ([Waiting](#waiting)).

For a pull request that changes the engine key, check before rebasing whether `main` has changed an engine input since the branch was cut: `git diff --name-only HEAD...origin/main`, against the inputs `scripts/engine/engine-key.sh --manifest` lists. If it has, build the rebased branch's engine before queueing: the queue checks the key of the merged result, not the branch's.

### Review

`main` requires one approval, and CodeRabbit gives it. Its reviews are limited, so it reviews only a pull request labelled `ai-review` (`.coderabbit.yaml`), and only once: what the pull request holds when the label is added, and no later push. Judge each pull request once its work is complete:

- **It warrants a review**, being large or complicated: add the label, `gh pr edit <number> --add-label ai-review`, and say that you did.
- **It doesn't:** approve it straight away with the comment `@coderabbitai approve`, and say that it was approved without a review.
- **The author says otherwise:** add the label to one they want reviewed, and approve one they say needs none.

The review usually arrives within 10 minutes of the label, or about 15 for a large pull request, and approves the pull request when it finds nothing. Its check passing only means the review ran: read its decision (`gh pr view <number> --json reviewDecision,mergeStateStatus,reviews`) and its inline threads, which that command doesn't return (the pull request's `reviewThreads`, through `gh api graphql`), before calling the pull request ready. Read them directly once 15 minutes have passed, whatever a watcher says. If it says its review limit is reached, wait the time it gives and ask once with the comment `@coderabbitai review`.

Answer every finding, once you have checked it against the code:

1. **Fix what's right.** Run the local checks the fixes call for again and push them before replying, since CodeRabbit checks a reply against what's pushed.
2. **Reply in each finding's thread**, so CodeRabbit gives feedback on the change:
   - **Fixed:** `@coderabbitai fixed in <commit>: <what changed>. Does this settle the finding?` Keep it all on one line: `@coderabbitai fixed` alone on its line is a command that doesn't check the fix, and without a question CodeRabbit may only react to the reply.
   - **Not fixed:** `@coderabbitai`, then the technical reason the code stands.

   A finding in the review's summary has no thread: answer all of those in one comment on the pull request that starts with `@coderabbitai`.
3. **Read each answer**, which usually comes within 3 minutes. CodeRabbit resolves a thread it's satisfied with; resolve one yourself if it agrees but leaves it open. If it says something is still wrong, go through these steps again for that finding. Where you still disagree, say why in the thread and leave it open.
4. **Ask for the approval** with the comment `@coderabbitai approve`, and nothing else in it, once every finding is settled, or the only ones left are those you disagree with and have answered. It resolves the threads still open, so don't send it before you have read every answer. Say which findings you left.

These replies don't count as reviews. They have a limit of their own, 25 messages an hour for each person, shared by every pull request and session, and `@coderabbitai review` and `@coderabbitai approve` count too. A message over the limit is dropped, not queued: wait the time CodeRabbit gives, then send it again.

### Waiting

Use GitHub's event streams where the account has them:

```sh
gh event listen --resource <PR URL> --timeout 30m --event \
  com.github.pull_request.check_suite.status.changed.v1,com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1
```

An event only says that something changed, and none from before the listener attached is replayed: read the pull request once it prints `Listening for events.`, and again after each event. The listener exits after its first event and each check suite sends its own, so run it again, or pass `--follow`, until `gh pr checks` shows every check finished.

Without event streams (a `gh` with no `event` command, or a 403 saying subscriptions aren't enabled, which a retry won't change), wait with `gh pr checks <number> --watch --fail-fast` for the checks and `gh run watch <id> --exit-status` for one run. Where only a loop will do (CodeRabbit's review, the merge queue), write it as a script file ([Scripts](#scripts)): read each value with its own `gh … --jq` call, give the loop a time limit, end it on changes requested as well as on approval, and have it print the review decision, the checks and the unresolved threads however it ends.

Read a job's log with `gh run view --job <id> --log`, or `gh api --allow-escape-sequences repos/clairbrowser/clair/actions/jobs/<id>/logs`. Fix what it shows, then push.

### The merge queue

The queue runs the merge gate on the commit that will land, with the macOS jobs the pull request's own run never ran, then merges it ([What runs](testing.md#what-runs)). A merge group that fails removes the pull request from the queue: fix it and queue it again. A branch can't be pushed to while its pull request is in the queue. The quality checks run that night, not in the queue.

Once it has merged, remove the worktree, then switch the main checkout to `main` and pull. If the main checkout has local changes, stop and ask the author.

## Scripts

Shell scripts target macOS: `/bin/bash` 3.2 and the BSD userland. Validate inputs that end up in XML or shell, and keep each script's test file, which sits beside it, up to date. [`scripts/README.md`](../scripts/README.md) says where a script lives, and a new one is added to its folder's `README.md`.

Whatever an agent runs that has a loop or several steps is written as a `#!/bin/bash` script file and run from there, never inline: the agent's shell is zsh, which doesn't word-split `$var`, so a loop over `"name x y"` passes one argument and `set -- $state` leaves one.

## The engine update pull request

A bot keeps one draft pull request open from the branch `engine-update` that moves the ungoogled-chromium pin. Fix the patches it lists by pushing to that branch; never force-push or rebase it, and leave starting its engine build to the author. [Updating the engine](building.md#updating-the-engine) has the rest.
