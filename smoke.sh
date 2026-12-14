#!/bin/bash
set -euo pipefail
file="RunFilament-macOS-$1.zip"
curl -fsSL --retry 2 "https://github.com/1ZoZ1/run-filament-releases/releases/download/v0.5.0/$file" -o "$file"
grep -F "  $file" checksums.txt | shasum -a 256 -c -
ditto -xk "$file" .
app="Run Filament.app/Contents"
plutil -lint "$app/Info.plist"
test "$("$app/MacOS/node" -p 'process.arch')" = "$1"
export RELAY_DATA_DIR="$RUNNER_TEMP/rf-studio"
launcher="$app/MacOS/RunFilament"
trap '"$launcher" --stop' EXIT
"$launcher" --no-open
"$app/MacOS/node" --input-type=module <<'JS'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const headers={'x-runfilament-admin':fs.readFileSync(process.env.RELAY_DATA_DIR+'/hub-admin.key','utf8').trim(),'x-runfilament-request':'1','Content-Type':'application/json'}
const url='http://127.0.0.1:4847'
assert.equal((await fetch(url)).status,200)
const run=async(p,v)=>{
const res=await fetch(url+'/api/hub/'+p,{headers,method:v?'POST':'GET',body:v?JSON.stringify(v):undefined})
assert(res.ok,p+' '+res.status)
return res.json()
}
assert.equal((await run('state')).hosted.phase,'Disconnected')
for(const p of ['/start.js','/start.css','/hub.js'])assert.equal((await fetch(url+p)).status,200)
const {spaces}=await run('spaces',{agent:'codex',blank:true,paths:[]})
assert((await run('state')).agents.some(a=>a.id==='gemini'))
assert((await (await fetch(url+'/start.js')).text()).includes('Which AI accounts do you have?'))
await run('hosted',{action:'local',project:spaces[0].id})
const proof=await run('hosted',{action:'test'})
assert((await run('state')).tasks.some(t=>t.id===proof.task&&t.state==='pending'))
await run('hosted',{action:'disconnect'})
await run('projects',{id:'notes',agent:'codex',label:'Notes',path:process.cwd()})
const task=await run('tasks',{projectId:'notes',title:'Launch test',brief:'Read this note.'})
assert((await run('state')).tasks.some(t=>t.title==='Launch test'))
console.log(process.arch,'dashboard, member integration and approval queue OK')
JS