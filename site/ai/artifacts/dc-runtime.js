// A small standalone runtime for the design-canvas files (*.dc.html) these
// artifacts were drawn in, so they run as plain pages. It covers what the
// files use: an <x-dc> template with {{path}} bindings in text and
// attributes, <sc-for list as> loops, on* handlers, ref callbacks,
// <dc-import name> child components, <helmet> head content, and a
// Component class (extends DCLogic) with props, state, setState,
// renderVals, componentDidMount and componentWillUnmount.
(function () {
  'use strict';

  class DCLogic {
    constructor(props) { this.props = props || {}; this.state = {}; }
    setState(patch) {
      const p = typeof patch === 'function' ? patch(this.state, this.props) : patch;
      this.state = Object.assign({}, this.state, p);
      if (this.__view) this.__view.schedule();
    }
    forceUpdate() { if (this.__view) this.__view.schedule(); }
    renderVals() { return {}; }
  }
  window.DCLogic = DCLogic;

  const BIND = /\{\{\s*([^}]+?)\s*\}\}/g;
  const camel = s => s.replace(/-([a-z])/g, (_, c) => c.toUpperCase());

  function lookup(scope, path) {
    let v = scope;
    for (const k of path.split('.')) { if (v == null) return undefined; v = v[k]; }
    return v;
  }
  // a whole-binding attribute keeps its value's type; mixed text is a string
  function evalText(text, scope) {
    const whole = text.match(/^\{\{\s*([^}]+?)\s*\}\}$/);
    if (whole) return lookup(scope, whole[1]);
    return text.replace(BIND, (_, p) => { const v = lookup(scope, p); return v == null ? '' : String(v); });
  }
  const literal = v => (typeof v === 'string' && v.trim() !== '' && !isNaN(v) ? Number(v) : v);

  // ---- component files ----
  const files = {};
  const headDone = new Set();
  function parseFile(html, url) {
    const doc = new DOMParser().parseFromString(html, 'text/html');
    const root = doc.querySelector('x-dc');
    const script = doc.querySelector('script[data-dc-script]');
    return {
      url,
      template: root,
      code: script ? script.textContent : 'class Component extends DCLogic {}',
      defaults: script && script.dataset.props ? JSON.parse(script.dataset.props) : {},
    };
  }
  function loadFile(url) {
    if (!files[url]) files[url] = fetch(url).then(r => {
      if (!r.ok) throw new Error(url + ': ' + r.status);
      return r.text();
    }).then(t => parseFile(t, url));
    return files[url];
  }
  function componentClass(file) {
    if (!file.cls) file.cls = new Function('DCLogic', file.code + '\n;return Component;')(DCLogic);
    return file.cls;
  }
  function applyHelmet(file) {
    if (headDone.has(file.url)) return;
    headDone.add(file.url);
    const helmet = file.template.querySelector('helmet');
    if (helmet) for (const n of helmet.children) document.head.appendChild(document.importNode(n, true));
  }
  function defaultProps(file) {
    const out = {};
    for (const [k, d] of Object.entries(file.defaults)) if (k[0] !== '$' && d && 'default' in d) out[k] = d.default;
    return out;
  }

  // ---- views: a compiled template bound to a scope, updated in place ----
  function compile(nodes, base) {
    const parts = [];
    const frag = document.createDocumentFragment();
    for (const src of nodes) {
      if (src.nodeType === 3) {
        const node = document.createTextNode(src.textContent);
        if (BIND.test(src.textContent)) {
          const text = src.textContent;
          parts.push(scope => { const v = evalText(text, scope); node.textContent = v == null ? '' : String(v); });
        }
        BIND.lastIndex = 0;
        frag.appendChild(node);
      } else if (src.nodeType === 1) {
        const tag = src.tagName.toLowerCase();
        if (tag === 'helmet') continue;
        if (tag === 'sc-for') { const r = compileFor(src, base); parts.push(r.update); frag.appendChild(r.anchor); continue; }
        if (tag === 'dc-import') { const r = compileImport(src, base); parts.push(r.update); frag.appendChild(r.el); continue; }
        const el = document.createElementNS(src.namespaceURI, src.localName);
        for (const a of src.attributes) {
          if (/^on[A-Z]/.test(a.name) || /^on[a-z]+$/.test(a.name) && a.value.includes('{{')) {
            const ev = a.name.slice(2).toLowerCase(), text = a.value;
            let fn = null;
            el.addEventListener(ev, e => fn && fn(e));
            parts.push(scope => { fn = evalText(text, scope); });
          } else if (a.name === 'ref') {
            const text = a.value; let done = null;
            parts.push(scope => { const fn = evalText(text, scope); if (typeof fn === 'function' && fn !== done) { done = fn; base.refs.push(() => fn(el)); } });
          } else if (a.value.includes('{{')) {
            const name = a.name, text = a.value;
            parts.push(scope => { const v = evalText(text, scope); if (v == null || v === false) el.removeAttribute(name); else el.setAttribute(name, String(v)); });
          } else {
            el.setAttribute(a.name, a.value);
          }
        }
        const inner = compile(src.childNodes, base);
        el.appendChild(inner.frag);
        parts.push(inner.update);
        frag.appendChild(el);
      }
    }
    return { frag, update: scope => { for (const p of parts) p(scope); } };
  }

  function compileFor(src, base) {
    const listPath = (src.getAttribute('list') || '').replace(/^\{\{\s*|\s*\}\}$/g, '');
    const as = src.getAttribute('as') || 'item';
    const anchor = document.createComment('sc-for');
    const items = []; // { nodes, update }
    return {
      anchor,
      update(scope) {
        const list = lookup(scope, listPath) || [];
        while (items.length > list.length) items.pop().nodes.forEach(n => n.remove());
        while (items.length < list.length) {
          const c = compile(src.childNodes, base);
          const nodes = [...c.frag.childNodes];
          const after = items.length ? items[items.length - 1].nodes.slice(-1)[0] : anchor;
          after.after(c.frag);
          items.push({ nodes, update: c.update });
        }
        list.forEach((item, i) => items[i].update(Object.assign(Object.create(scope), { [as]: item, index: i })));
      },
    };
  }

  function compileImport(src, base) {
    const el = document.createElement('div');
    const size = (src.getAttribute('hint-size') || '').split(',');
    el.style.cssText = 'position: relative;' + (size[0] ? 'width:' + size[0] + ';' : '') + (size[1] ? 'height:' + size[1] + ';' : '');
    const name = src.getAttribute('name');
    const url = new URL(name + '.dc.html', base.url).href;
    const attrs = [...src.attributes].filter(a => !['name', 'hint-size'].includes(a.name));
    let child = null, pending = null;
    loadFile(url).then(file => mount(el, file, pending || {})).then(c => { child = c; if (pending) child.setProps(pending); });
    return {
      el,
      update(scope) {
        const props = {};
        for (const a of attrs) props[camel(a.name)] = a.value.includes('{{') ? evalText(a.value, scope) : literal(a.value);
        pending = props;
        if (child) child.setProps(props);
      },
    };
  }

  function mount(host, file, props) {
    applyHelmet(file);
    const Cls = componentClass(file);
    const instance = new Cls(Object.assign(defaultProps(file), props));
    const base = { url: file.url, refs: [] };
    const view = compile(file.template.childNodes, base);
    let queued = false, mounted = false;
    const render = () => {
      queued = false;
      const vals = instance.renderVals ? instance.renderVals() || {} : {};
      view.update(Object.assign({}, instance.props, vals));
      const refs = base.refs.splice(0);
      refs.forEach(f => f());
    };
    instance.__view = {
      schedule() { if (!queued && mounted) { queued = true; queueMicrotask(render); } },
    };
    render();
    host.appendChild(view.frag);
    mounted = true;
    if (instance.componentDidMount) instance.componentDidMount();
    return {
      instance,
      setProps(p) { instance.props = Object.assign(defaultProps(file), p); render(); },
    };
  }

  // ---- entry points: an inline <x-dc> page, or <div data-dc-root="File.dc.html"> ----
  function start() {
    const inline = document.querySelector('body > x-dc');
    if (inline) {
      const script = document.querySelector('script[data-dc-script]');
      const file = parseFile(document.documentElement.outerHTML, location.href);
      inline.remove();
      if (script) script.remove();
      files[location.href] = Promise.resolve(file);
      mount(document.body, file, {});
    }
    for (const host of document.querySelectorAll('[data-dc-root]')) {
      loadFile(new URL(host.dataset.dcRoot, location.href).href).then(file => mount(host, file, {}));
    }
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
