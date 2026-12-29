#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
export PORT
WEB_META_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

run_timed() {
  /usr/bin/time -p "$@"
}

run_timed mkdir -p "$PROJECT_DIR/dist" "$WEB_META_DIR"
run_timed npm install --ignore-scripts --no-audit --no-fund
run_timed node -e 'const fs=require("fs");const path=require("path");const src=path.join(process.cwd(),"public");const dest=path.join(process.cwd(),"dist");fs.rmSync(dest,{recursive:true,force:true});fs.cpSync(src,dest,{recursive:true});if(!fs.existsSync(path.join(dest,"index.html")))throw Error("Build did not produce dist/index.html");console.log(`Built static app at ${dest}`)'
run_timed node -e 'const fs=require("fs");const path=require("path");const project=process.cwd();const output={project,directory:path.join(project,"dist")};fs.writeFileSync(path.join(process.env.OPENCODE_WEB_DIR||"/home/runner/work/_temp/omgithub-web","deployment-output.json"),JSON.stringify(output)+"\n");console.log("Wrote deployment-output.json")'
exec /usr/bin/time -p node "$PROJECT_DIR/server.js"
