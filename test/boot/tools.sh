#!/bin/bash
# Start check of the Node, Rust, uv and Bun tools in the guest: each tool reports
# its version and does one piece of real work with the image's libraries.
set -euo pipefail
tools=/mnt/tools
export PATH=$tools/node/bin:$tools/rust/bin:$tools/uv:$tools/bun:$PATH
export CARGO_HOME=/tmp/cargo UV_CACHE_DIR=/tmp/uv-cache UV_PYTHON_DOWNLOADS=never
cd /tmp

node --version
npm --version
node -e 'require("node:crypto").randomBytes(8); console.log("node runs a program")'

rustc --version
cargo --version
cargo new -q --vcs none hello
cargo run -q --offline --manifest-path hello/Cargo.toml

uv --version
"$tools/python/bin/python3" -c 'import ssl, sqlite3; print("standalone python runs")'
uv venv -q --python "$tools/python/bin/python3" venv
venv/bin/python -c 'print("uv environment runs")'
uv venv -q --python /usr/bin/python3 system-venv
system-venv/bin/python -c 'print("uv environment on the image python runs")'

bun --version
echo 'const name: string = "bun runs TypeScript"; console.log(name)' >hello.ts
bun run hello.ts
