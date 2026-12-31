# Nimble

Talk to your Mac and it does the clicking. For Macs with Apple silicon and macOS 26 or later.

This is the source code of the Mac app. Get the finished app at [nimblemac.com](https://nimblemac.com).

## What is here

- `Sources/` the app
- `Tests/` its tests
- `mark/` the moving logo
- `practice/` two made-up websites for trying commands

Accounts, payments and the website run on our own server. That code is not in this repository.

## Try it

```
./build-app.sh preview
```

Then open `dist/Nimble Preview.app`. It talks to a pretend server, and the email code is 123456.

Run the tests with `swift test`.

## License

The code is open source under the [GNU GPL, version 3](LICENSE). If you share a changed version, you must share its source code under the same license.

The license does not cover the Nimble name and logo. Please give your own version another name and look. The font and the 3D library have their own licenses, in `Resources/`.
