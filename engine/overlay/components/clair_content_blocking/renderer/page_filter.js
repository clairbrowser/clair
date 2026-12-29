// Copyright (c) 2020-2024 The Brave Authors. All rights reserved.
// Copyright 2026 The Clair Authors
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

// The part of hiding that a stylesheet can't do by itself. It runs in an
// isolated world of a page, where the page can't see or change it, and only in
// a page that filter lists apply to. Adapted from Brave's
// content_cosmetic.ts and procedural_filters.ts, with uBlock Origin's meaning
// where theirs differ.
//
// - Generic selectors: it collects the classes and IDs the page uses and asks
//   the browser which of them lists hide.
// - Procedural rules, such as `:has-text()` and `:remove()`: it finds what they
//   match, again as the page changes.
//
// PageFilterAgent calls the function this evaluates to:
// - `rules`: the procedural rules, as the adblock crate describes them.
// - `usesGeneric`: whether to ask for generic selectors.
// - `askForSelectors(classes, ids)`: the answer goes into a stylesheet.
// - `addStyle(css)`: adds a stylesheet.
(function(rules, usesGeneric, askForSelectors, addStyle) {
  'use strict';

  // The page is looked at again at most this often.
  const kSpacing = 100;
  // A look at the whole page for procedural rules may take this share of the
  // time at most: on a page where it's slow, it's done less often.
  const kProceduralShare = 0.1;
  const kLongestSpacing = 5000;
  // Past this many changed elements in a second, watching each change costs
  // more than looking at the whole page now and then. After a while of that,
  // the page is watched again.
  const kBusyChanges = 1000;
  const kBusySpacing = 500;
  const kBusyTime = 10000;

  // --- The DOM ---
  // A form's control, or an image, may be called `getAttribute` or `children`,
  // and then stands in for its form's or document's own, in this world too. So
  // nothing is called on a node directly.

  const method = (type, name) =>
      Function.prototype.call.bind(type.prototype[name]);
  const getter = (type, name) => Function.prototype.call.bind(
      Object.getOwnPropertyDescriptor(type.prototype, name).get);

  const attributeOf = method(Element, 'getAttribute');
  const attributeNamesOf = method(Element, 'getAttributeNames');
  const hasAttribute = method(Element, 'hasAttribute');
  const setAttribute = method(Element, 'setAttribute');
  const removeAttribute = method(Element, 'removeAttribute');
  const classesOf = getter(Element, 'classList');
  const childrenOf = getter(Element, 'children');
  const firstChildOf = getter(Element, 'firstElementChild');
  const parentOf = getter(Node, 'parentElement');
  const textOf = getter(Node, 'textContent');
  const isInDocument = getter(Node, 'isConnected');
  const nodeTypeOf = getter(Node, 'nodeType');
  const matches = method(Element, 'matches');
  const closest = method(Element, 'closest');
  const remove = method(Element, 'remove');
  const findIn = method(Element, 'querySelectorAll');
  const findInDocument = method(Document, 'querySelectorAll');
  const find = (root, selector) =>
      root === document ? findInDocument(root, selector)
                        : findIn(root, selector);

  // --- Generic selectors ---

  const knownClasses = new Set();
  const knownIDs = new Set();
  let newClasses = [];
  let newIDs = [];

  const collect = (element) => {
    const id = attributeOf(element, 'id');
    if (id && !knownIDs.has(id)) {
      knownIDs.add(id);
      newIDs.push(id);
    }
    for (const name of classesOf(element)) {
      if (!knownClasses.has(name)) {
        knownClasses.add(name);
        newClasses.push(name);
      }
    }
  };

  const collectWithin = (root) => {
    const elements = find(root, '[id],[class]');
    for (const element of elements) {
      collect(element);
    }
    return elements.length;
  };

  const askForNew = () => {
    if (newClasses.length === 0 && newIDs.length === 0) {
      return;
    }
    askForSelectors(newClasses, newIDs);
    newClasses = [];
    newIDs = [];
  };

  // --- Procedural rules ---

  // `text`, which may be quoted, as a test of a string: a regular expression
  // when it's written as one, and otherwise `plain(text, value)`. A path such
  // as /market/item isn't one, for the flags.
  const testOf = (text, plain) => {
    if (text.length > 1 && text.startsWith('"') && text.endsWith('"')) {
      text = text.slice(1, -1);
    }
    const parts = /^\/(.+)\/([gimu]*)$/s.exec(text);
    if (parts) {
      const expression = new RegExp(parts[1], parts[2]);
      return (value) => value.search(expression) !== -1;
    }
    return (value) => plain(text, value);
  };
  const contains = (text, value) => value.includes(text);
  const equals = (text, value) => value === text;

  const matchesText = (arg) => {
    const test = testOf(arg, contains);
    return (element) => test(textOf(element));
  };

  // `name` or `name=value`, each quoted, a regular expression or neither.
  const matchesAttribute = (arg) => {
    const parts = /^("[^"]*"|\/(?:[^\/\\]|\\.)*\/[a-z]*|[^=]*)(?:=(.*))?$/s
        .exec(arg);
    const testName = testOf(parts[1], equals);
    const testValue =
        parts[2] === undefined ? () => true : testOf(parts[2], equals);
    return (element) => attributeNamesOf(element).some(
        (name) => testName(name) && testValue(attributeOf(element, name)));
  };

  const matchesStyle = (pseudo) => (arg) => {
    const colon = arg.indexOf(':');
    if (colon === -1) {
      throw new Error('no value');
    }
    const property = arg.slice(0, colon).trim();
    const test = testOf(arg.slice(colon + 1).trim(), equals);
    return (element) => {
      const style = getComputedStyle(element, pseudo);
      return style !== null && test(style.getPropertyValue(property));
    };
  };

  const hasTextOfLength = (arg) => {
    const length = parseInt(arg, 10);
    return (element) => textOf(element).length >= length;
  };

  const upward = (arg) => {
    const levels = Number(arg);
    if (!Number.isInteger(levels)) {
      // For its errors, now.
      matches(new Image(), arg);
      return (element) => {
        const parent = parentOf(element);
        const found = parent && closest(parent, arg);
        return found ? [found] : [];
      };
    }
    if (levels < 1 || levels >= 256) {
      throw new Error('not a number of levels');
    }
    return (element) => {
      let found = element;
      for (let i = 0; i < levels && found !== null; ++i) {
        found = parentOf(found);
      }
      return found === null ? [] : [found];
    };
  };

  const xpath = (arg) => {
    const expression = new XPathEvaluator().createExpression(arg);
    return (node) => {
      const result = expression.evaluate(
          node, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE);
      const found = [];
      for (let i = 0; i < result.snapshotLength; ++i) {
        const item = result.snapshotItem(i);
        if (nodeTypeOf(item) === Node.ELEMENT_NODE) {
          found.push(item);
        }
      }
      return found;
    };
  };

  // More of a selector after another operator: what it finds from there.
  const selector = (arg) => {
    const trimmed = arg.trimStart();
    if (/^[+~]/.test(trimmed)) {
      return (element) => {
        const parent = parentOf(element);
        if (parent === null) {
          return [];
        }
        const place =
            Array.prototype.indexOf.call(childrenOf(parent), element) + 1;
        return find(
            parent, `:scope > :nth-child(${place}) ${trimmed}`);
      };
    }
    if (arg !== trimmed || trimmed.startsWith('>')) {
      return (element) => find(element, `:scope ${trimmed}`);
    }
    return (element) => matches(element, arg) ? [element] : [];
  };

  // Operators that keep an element or not.
  const kTests = {
    'has-text': matchesText,
    'matches-attr': matchesAttribute,
    'matches-css': matchesStyle(null),
    'matches-css-after': matchesStyle('::after'),
    'matches-css-before': matchesStyle('::before'),
    'min-text-length': hasTextOfLength,
  };
  // Operators that go from an element to others.
  const kSteps = {
    'css-selector': selector,
    'upward': upward,
    'xpath': xpath,
  };

  // A function that gives the set of elements the operators find in the page.
  const finderOf = (operators) => {
    const steps = operators.map(({type, arg}, index) => {
      if (type === 'matches-path') {
        const test = testOf(arg, contains);
        return (nodes) =>
            test(location.pathname + location.search) ? nodes : [];
      }
      const everything = (nodes) =>
          nodes[0] === document ? find(document, '*') : nodes;
      if (Object.hasOwn(kTests, type)) {
        const test = kTests[type](arg);
        return (nodes) => Array.prototype.filter.call(everything(nodes), test);
      }
      if (!Object.hasOwn(kSteps, type)) {
        throw new Error(`unknown operator ${type}`);
      }
      const step = kSteps[type](arg);
      return (nodes) => {
        if (nodes[0] === document && type === 'css-selector') {
          return find(document, arg);
        }
        const found = new Set();
        for (const node of type === 'xpath' ? nodes : everything(nodes)) {
          for (const element of step(node)) {
            found.add(element);
          }
        }
        return Array.from(found);
      };
    });
    return () => {
      let nodes = [document];
      for (const step of steps) {
        nodes = step(nodes);
        if (nodes.length === 0) {
          return nodes;
        }
      }
      return nodes[0] === document ? [] : nodes;
    };
  };

  // Elements to style get an attribute with a name the page can't guess, and
  // stylesheets go by those. By the style: the attribute, and the elements that
  // have it.
  const styles = new Map();
  const styleFor = (style) => {
    let entry = styles.get(style);
    if (!entry) {
      const random = crypto.getRandomValues(new Uint32Array(3));
      const attribute =
          'a' + Array.from(random, (part) => part.toString(36)).join('');
      entry = {attribute, styled: new Set(), found: new Set()};
      styles.set(style, entry);
      addStyle(`[${attribute}]{${style}}`);
    }
    return entry;
  };

  const kActions = {
    'remove': () => (element) => remove(element),
    'remove-attr': (arg) => {
      const test = testOf(arg, equals);
      return (element) => {
        for (const name of attributeNamesOf(element)) {
          if (test(name)) {
            removeAttribute(element, name);
          }
        }
      };
    },
    'remove-class': (arg) => {
      const test = testOf(arg, equals);
      return (element) => {
        for (const name of Array.from(classesOf(element))) {
          if (test(name)) {
            classesOf(element).remove(name);
          }
        }
      };
    },
  };

  const compile = ({selector, action}) => {
    const search = finderOf(selector);
    if (action && action.type !== 'style') {
      const act = kActions[action.type](action.arg);
      return () => {
        for (const element of search()) {
          act(element);
        }
      };
    }
    const entry = styleFor(action ? action.arg : 'display:none!important');
    // Hiding an element changes its computed style, so a rule that goes by
    // that would show it again.
    const kept =
        selector.some(({type}) => type.startsWith('matches-css')) && new Set();
    return () => {
      for (const element of search()) {
        entry.found.add(element);
        if (kept) {
          kept.add(element);
        }
      }
      if (kept) {
        for (const element of kept) {
          if (isInDocument(element)) {
            entry.found.add(element);
          } else {
            kept.delete(element);
          }
        }
      }
    };
  };

  // A rule that can't be read, or fails, loses only itself.
  const compiled = new Set();
  for (const rule of rules) {
    try {
      compiled.add(compile(rule));
    } catch (e) {
    }
  }

  const applyRules = () => {
    for (const rule of compiled) {
      try {
        rule();
      } catch (e) {
        compiled.delete(rule);
      }
    }
    for (const entry of styles.values()) {
      for (const element of entry.styled) {
        if (!entry.found.has(element)) {
          removeAttribute(element, entry.attribute);
        }
      }
      for (const element of entry.found) {
        if (!hasAttribute(element, entry.attribute)) {
          setAttribute(element, entry.attribute, '');
        }
      }
      entry.styled = entry.found;
      entry.found = new Set();
    }
  };

  // --- Watching the page ---

  // A function that runs `work` soon, once for any number of calls, and no
  // sooner after the last time than `spacing()`.
  const spaced = (work, spacing) => {
    let timer = 0;
    let next = 0;
    return () => {
      if (timer === 0) {
        timer = setTimeout(() => {
          timer = 0;
          work();
          next = performance.now() + spacing();
        }, Math.max(0, next - performance.now()));
      }
    };
  };

  const askSoon = spaced(askForNew, () => kSpacing);

  let rulesTook = 0;
  const applySoon = spaced(() => {
    const start = performance.now();
    applyRules();
    rulesTook = performance.now() - start;
  }, () => Math.min(kLongestSpacing,
                    Math.max(kSpacing, rulesTook / kProceduralShare)));

  const lookAtEverything = () => {
    if (usesGeneric) {
      collectWithin(document);
      askForNew();
    }
    if (compiled.size > 0) {
      applySoon();
    }
  };

  let secondStarted = 0;
  let changes = 0;
  const isBusy = (count) => {
    const now = performance.now();
    if (now > secondStarted + 1000) {
      secondStarted = now;
      changes = 0;
    }
    changes += count;
    return changes > kBusyChanges;
  };

  const observer = new MutationObserver((mutations) => {
    const added = new Set();
    let count = 0;
    for (const {type, target, attributeName, addedNodes} of mutations) {
      if (type === 'attributes') {
        if (usesGeneric && /^(?:id|class)$/.test(attributeName)) {
          collect(target);
          ++count;
        }
        continue;
      }
      for (const node of addedNodes) {
        if (nodeTypeOf(node) === Node.ELEMENT_NODE) {
          added.add(node);
        }
      }
    }
    let busy = isBusy(count + added.size);
    if (usesGeneric) {
      for (const node of added) {
        // Too much to look through piece by piece: once over the whole page is
        // less.
        if (busy) {
          break;
        }
        // Looking through its parent finds it.
        if (added.has(parentOf(node))) {
          continue;
        }
        collect(node);
        busy = firstChildOf(node) !== null && isBusy(collectWithin(node));
      }
      askSoon();
    }
    if (compiled.size > 0) {
      applySoon();
    }
    if (busy) {
      lookNowAndThen();
    }
  });

  // What else than new elements a rule goes by.
  const uses = (...types) => rules.some(
      ({selector}) => selector.some(({type}) => types.includes(type)));
  const usesText = uses('has-text', 'min-text-length');
  const usesAttributes = uses('matches-attr');

  const watch = () => {
    // The document and not its root element, which document.open() replaces.
    // The attributes that styleFor() adds may be seen too, but change nothing
    // more, so they cost one more look.
    observer.observe(document, {
      subtree: true,
      childList: true,
      characterData: usesText,
      attributes: true,
      ...(!usesAttributes && {attributeFilter: ['id', 'class']}),
    });
  };

  const lookNowAndThen = () => {
    observer.disconnect();
    lookAtEverything();
    const end = performance.now() + kBusyTime;
    const timer = setInterval(() => {
      if (performance.now() > end) {
        clearInterval(timer);
        watch();
      }
      lookAtEverything();
    }, kBusySpacing);
  };

  if (usesGeneric || compiled.size > 0) {
    watch();
    lookAtEverything();
  }
})
