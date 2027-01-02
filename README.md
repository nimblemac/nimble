# Nimble

Talk to your Mac and it does the clicking. For Macs with Apple silicon and macOS 26 or later.

This is the source code of the Mac app. Get the finished app at [nimblemac.com](https://nimblemac.com).

## What is here

- `Sources/` the app
- `Tests/` its tests
- `mark/` the glass N in the window (`mark/build.sh` turns it into `Resources/mark.js`)
- `practice/` two made-up websites for trying commands

Accounts, payments and the website run on our own server. That code is not in this repository.

## Try it

Nimble runs its own AI with [llama.cpp](https://github.com/ggml-org/llama.cpp/releases). Download build b13876 for macOS on Apple silicon, and put `llama-server`, its `.dylib` files and its `LICENSE` in a folder named `runner/`. Then:

```
./build-app.sh preview
```

Then open `dist/Nimble Preview.app`. It talks to a pretend server, and the email code is 123456.

Run the tests with `swift test`.

## License

The code is open source under the [GNU GPL, version 3](LICENSE). If you share a changed version, you must share its source code under the same license.

The license does not cover the Nimble name and logo. Please give your own version another name and look.

The typeface is [Mona Sans](Resources/mona-sans-LICENSE.txt), the 3D library is [three.js](Resources/three-LICENSE.txt), and the AI runs on llama.cpp (MIT). The AI itself, Holo 3.1 9B (Apache 2.0), is downloaded by the app. Each has its own license.
