# Tests

`docs/testing.md` has the whole policy: the kinds of test, when to add one, how to keep it cheap and what each change to one owes.

## Runtime tests (`tests/runtime/`)

Each test launches the packaged app: 6 s before its first step and 26 s on average, every night and before a release, and one that fails there fails `main` for everyone who merged that day. The answer to "does this need a runtime test?" is no, unless the table in "The kinds of test" says otherwise.

- **Only for** what needs the engine, a real relaunch, the data folder or the keychain, the package, another process, or the keyboard or pointer crossing between `ClairUI` and a page. Its comment says which. A decision `ClairUI` makes is a unit test; engine C++ that includes no Chromium header is a script test.
- **Extend a launch before adding one.** Read the whole class, find a test with the same launch and add the steps there. Keep a scenario under about 60 s, with a message on each assertion that names its step.
- **Cheap.** Wait on a condition (`Harness.wait`, `waitForTabs`, `appears(within:)`, never `waitForExistence`); a `Task.sleep` needs a comment saying what can't be waited for. Load only `tests/runtime/pages`. Check everything a relaunch can show after one relaunch.
- **Kept whatever else goes:** what the build-pipeline spec's "Runtime suite contents" and "Native window coverage" list.
- **Say what it cost** in the pull request, and merge or remove what the new test supersedes ("Maintaining tests").
- **A retried pass is a bug:** fix or delete the test, never lengthen its timeout.
- **Never run the suite in CI yourself.** After changing it, check that it compiles, and leave running it to the night:

  ```sh
  xcodebuild -project tests/runtime/ClairRuntimeTests.xcodeproj -scheme ClairRuntimeTests -destination "platform=macOS,arch=arm64" build-for-testing
  ```

  `tests/runtime/run.sh` runs locally too, but it deletes the current user's Clair data, keychain item and preferences.

## The probe (`tests/probe/`)

For comparing Clair with Dia or another build, and for checking how something looks or resizes. Its `README.md` has the commands; improve the tooling there, never rebuild it in a scratchpad.

- Start Clair with `tests/probe/launch-clair.sh`, never another copy: XCUITest attaches to whatever Launch Services knows, and can launch a build with the author's real profile and keychain.
- The first probe run and the first debugger attach each show a macOS permission prompt on the author's screen. Ask the author; don't wait on a hung run. Never kill an attached `lldb`: that kills the app.
- Write every probe loop and multi-step helper as a script file.
- Don't commit the screenshots or recordings.
