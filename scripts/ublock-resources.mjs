// Writes uBlock Origin's scriptlets and redirect resources as one file in the
// form adblock-rust loads (its `Resource`): resources.json, which Clair ships
// and builds each content blocking engine with. update-bundled-lists.sh runs it.
//
//   node ublock-resources.mjs <uBlock Origin's source> <resources.json> [list…]
//
// It says which scriptlets the lists name that the file lacks: a filter list may
// be ahead of the release.

import {readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';

// The permission of what uBlock Origin keeps for its own lists
// (`requiresTrust`). clair_adblock's TRUSTED is the same bit.
const kTrusted = 1;

const kMimeTypes = {
  css: 'text/css',
  gif: 'image/gif',
  html: 'text/html',
  js: 'application/javascript',
  json: 'application/json',
  mp3: 'audio/mp3',
  mp4: 'video/mp4',
  png: 'image/png',
  txt: 'text/plain',
  xml: 'text/xml',
};

const fail = (message) => {
  console.error(`ublock-resources: ${message}`);
  process.exit(1);
};

const [source, output, ...lists] = process.argv.slice(2);
if (!output) {
  fail('usage: ublock-resources.mjs <source> <resources.json> [list…]');
}
const load = (path) => import(pathToFileURL(resolve(source, path)).href);

const resources = [];
const names = new Set();
const add = (resource, requiresTrust) => {
  for (const name of [resource.name, ...resource.aliases]) {
    // adblock-rust would leave the whole resource out.
    if (names.has(name)) {
      fail(`two resources are called ${name}`);
    }
    names.add(name);
  }
  resources.push({...resource, ...(requiresTrust && {permission: kTrusted})});
};

const {builtinScriptlets} = await load('src/js/resources/scriptlets.js');
for (const scriptlet of builtinScriptlets) {
  const {name, aliases = [], dependencies = [], requiresTrust} = scriptlet;
  const code = scriptlet.fn.toString();
  // The others are what scriptlets share. A list can't name them.
  const isShared = name.endsWith('.fn');
  // What adblock-rust calls it by.
  if (!isShared && !/^function\s+[^(){}\s]+\s*\(/.test(code)) {
    fail(`${name} isn't a function with a name`);
  }
  add({
    name,
    aliases,
    kind: {mime: isShared ? 'fn/javascript' : 'application/javascript'},
    content: Buffer.from(code).toString('base64'),
    ...(dependencies.length > 0 && {dependencies}),
  }, requiresTrust);
}
for (const {name, dependencies = []} of builtinScriptlets) {
  for (const dependency of dependencies) {
    if (!names.has(dependency)) {
      fail(`${name} needs ${dependency}, which there isn't`);
    }
  }
}

const {default: redirects} = await load('src/js/redirect-resources.js');
for (const [name, {alias = [], params, requiresTrust}] of redirects) {
  // One that takes the request's address is a page of the extension's own.
  if (params) {
    continue;
  }
  const extension = name.includes('.') ? name.split('.').pop() : 'txt';
  if (!kMimeTypes[extension]) {
    fail(`${name} is of an unknown type`);
  }
  add({
    name,
    aliases: [alias].flat(),
    kind: {mime: kMimeTypes[extension]},
    content: readFileSync(join(source, 'src/web_accessible_resources', name))
                 .toString('base64'),
  }, requiresTrust);
}

// One to a line, so that an update's changes can be read.
writeFileSync(
    output,
    `[\n${resources.map((each) => JSON.stringify(each)).join(',\n')}\n]\n`);

const missing = new Set();
for (const list of lists) {
  const named = readFileSync(list, 'utf8').matchAll(/##\+js\(\s*([^,)\s]+)/g);
  for (const [, name] of named) {
    if (!names.has(name.endsWith('.js') ? name : `${name}.js`)) {
      missing.add(name);
    }
  }
}
console.log(`${resources.length} resources`);
if (missing.size > 0) {
  console.log(`not in this release: ${[...missing].sort().join(', ')}`);
}
