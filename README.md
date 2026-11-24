# Lexi

## Testing

To run the test suite, open the Lexi project in Xcode and press Cmd+U. You must have a simulator or real device selected as your build destination so the hosted unit tests can run.

To run the tests from the command line instead:

```bash
xcodebuild test -project Lexi.xcodeproj -scheme Lexi -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

It may take a few minutes to complete. If the output ends with something like this, it passed all tests:

```
Test session results, code coverage, and logs:
	/Users/skylerspaeth/Library/Developer/Xcode/DerivedData/Lexi-xxxxxxxxxxxxxxxxxxxxxxxxxxxx/Logs/Test/Test-Lexi-2026.11.23_20-06-14--0600.xcresult

** TEST SUCCEEDED **
```
