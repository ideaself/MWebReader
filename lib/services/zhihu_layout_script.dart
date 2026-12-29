/// 判断是否为知乎网页域名（含 zhuanlan 等子域名）。
bool isZhihuWebUrl(String url) {
  final uri = Uri.tryParse(url);
  final host = uri?.host.toLowerCase() ?? '';
  return host == 'zhihu.com' || host.endsWith('.zhihu.com');
}

/// 知乎网页版去左侧竖向导航栏 + 锁定横向漂移脚本。
///
/// 背景：知乎新版 TShape 布局给整页引入 `--sidenav-width`（58/176px）、
/// 固定 40px 外壳占位和 `--tshape-page-min-width`（最小约 722/1042px）。
/// 在本 App 的 WebView 中布局视口（innerWidth ≈ 1210px）远大于可见客户区
/// （documentElement.clientWidth ≈ 385px），再叠加 `html { zoom }` 捏合缩放，
/// 正文会被左栏和最小宽度推到右侧并产生大范围横向滚动。
///
/// 处理策略：
/// 1. 左栏宽度变量与最小页宽归零，识别并隐藏左栏 `<aside>` 及其外层 flex 占位分支；
/// 2. 正文外壳与主列宽度统一收敛到 `clientWidth / zoom`（局部 CSS 变量下发，
///    字体照常放大，正文按可见宽度重新换行），窄屏隐藏右侧边栏；
/// 3. 根节点 `overflow-x: clip` + 横向滚动事件兜底归零（不影响纵向滚动和弹窗内滚动）。
const String kZhihuLayoutFixScript = r'''
(function() {
  if (!/(^|\.)zhihu\.com$/.test(location.hostname)) return;
  if (window.__readerZhihuFixInstalled__) {
    if (typeof window.__readerZhihuRouteChanged__ === 'function') {
      window.__readerZhihuRouteChanged__();
    } else if (typeof window.__updateZhihuLayout__ === 'function') {
      window.__updateZhihuLayout__();
    }
    return;
  }
  window.__readerZhihuFixInstalled__ = true;

  var root = document.documentElement;
  if (!root) return;

  var STYLE_ID = 'reader-zhihu-layout-style';
  function ensureStyle() {
    var style = document.getElementById(STYLE_ID);
    if (style) return;
    style = document.createElement('style');
    style.id = STYLE_ID;
    style.textContent = [
      'html.reader-zhihu-active {',
      '  --sidenav-width: 0px !important;',
      '  --tshape-page-min-width: 0px !important;',
      '  overflow-x: clip !important;',
      '  overscroll-behavior-x: none !important;',
      '}',
      'html.reader-zhihu-active body {',
      '  overflow-x: clip !important;',
      '  overscroll-behavior-x: none !important;',
      '}',
      'html.reader-zhihu-active .GlobalLeftSideBar,',
      'html.reader-zhihu-active [data-za-detail-view-path-module="LeftSideBar"],',
      'html.reader-zhihu-active aside[class*="LeftSideBar"],',
      'html.reader-zhihu-active [class*="GlobalLeftSideBar"],',
      'html.reader-zhihu-active [data-reader-zhihu-rail="1"],',
      'html.reader-zhihu-active [data-reader-zhihu-rail-slot="1"] {',
      '  display: none !important;',
      '  visibility: hidden !important;',
      '  pointer-events: none !important;',
      '  width: 0 !important;',
      '  min-width: 0 !important;',
      '  max-width: 0 !important;',
      '  flex: 0 0 0 !important;',
      '  margin-left: 0 !important;',
      '  margin-right: 0 !important;',
      '  padding-left: 0 !important;',
      '  padding-right: 0 !important;',
      '  overflow: hidden !important;',
      '  transition: none !important;',
      '}',
      'html.reader-zhihu-active [data-reader-zhihu-shell="1"] {',
      '  display: flex !important;',
      '  flex-direction: row !important;',
      '  justify-content: flex-start !important;',
      '  width: var(--reader-zhihu-col-css-width) !important;',
      '  min-width: 0 !important;',
      '  max-width: var(--reader-zhihu-col-css-width) !important;',
      '  margin-left: 0 !important;',
      '  margin-right: 0 !important;',
      '  padding-left: 0 !important;',
      '  padding-right: 0 !important;',
      '  overflow-x: clip !important;',
      '}',
      'html.reader-zhihu-active [data-reader-zhihu-shell-spacer="1"] {',
      '  display: none !important;',
      '  width: 0 !important;',
      '  min-width: 0 !important;',
      '  flex: 0 0 0 !important;',
      '  margin: 0 !important;',
      '  padding: 0 !important;',
      '}',
      'html.reader-zhihu-active [data-reader-zhihu-main-shell="1"] {',
      '  --container-width: var(--reader-zhihu-col-css-width) !important;',
      '  --container-main-column-width: var(--reader-zhihu-col-css-width) !important;',
      '  --container-main-column-padding-x: 0px !important;',
      '  --container-padding-x: 0px !important;',
      '  --right-sidebar-width: 0px !important;',
      '  width: var(--reader-zhihu-col-css-width) !important;',
      '  min-width: 0 !important;',
      '  max-width: var(--reader-zhihu-col-css-width) !important;',
      '  flex: 0 0 var(--reader-zhihu-col-css-width) !important;',
      '  margin-left: 0 !important;',
      '  margin-right: 0 !important;',
      '  padding-left: 0 !important;',
      '  padding-right: 0 !important;',
      '}',
      'html.reader-zhihu-narrow {',
      '  --container-main-column-width: var(--reader-zhihu-col-css-width) !important;',
      '  --container-main-column-padding-x: 0px !important;',
      '  --right-sidebar-width: 0px !important;',
      '}',
      'html.reader-zhihu-active [data-reader-zhihu-main-shell="1"] .Question-sideColumn,',
      'html.reader-zhihu-active [data-reader-zhihu-main-shell="1"] .Topstory-sideColumn,',
      'html.reader-zhihu-narrow .Question-sideColumn,',
      'html.reader-zhihu-narrow .Topstory-sideColumn,',
      'html.reader-zhihu-narrow [data-tshape-right-sidebar] {',
      '  display: none !important;',
      '  visibility: hidden !important;',
      '}',
      'html.reader-zhihu-narrow .Question-mainColumn,',
      'html.reader-zhihu-narrow .Topstory-mainColumn {',
      '  width: var(--reader-zhihu-col-css-width) !important;',
      '  min-width: 0 !important;',
      '  max-width: var(--reader-zhihu-col-css-width) !important;',
      '  margin-left: 0 !important;',
      '  margin-right: 0 !important;',
      '}'
    ].join('\n');
    (document.head || root).appendChild(style);
  }

  root.classList.add('reader-zhihu-active');

  function zNow() {
    return parseFloat(root.getAttribute('data-zoom')) || parseFloat(root.style.zoom) || 1;
  }

  function lockHorizontal() {
    var sx = window.scrollX || window.pageXOffset || root.scrollLeft || 0;
    if (sx !== 0) {
      var sy = window.scrollY || window.pageYOffset || 0;
      window.scrollTo(0, sy);
      root.scrollLeft = 0;
      if (document.body) document.body.scrollLeft = 0;
    }
  }

  function updateColWidth() {
    var cw = root.clientWidth;
    if (cw <= 0) return;
    var colCss = Math.max(1, cw / zNow());
    var next = colCss.toFixed(2) + 'px';
    if (root.style.getPropertyValue('--reader-zhihu-col-css-width') !== next) {
      root.style.setProperty('--reader-zhihu-col-css-width', next);
    }
    root.classList.toggle('reader-zhihu-narrow', cw < 960);
  }

  var MAIN_SELECTORS = [
    '.Question-mainColumn', '.Topstory-mainColumn', '.Post-Row-Content-left',
    '.QuestionPage', '.Question-main', 'main', '[role="main"]', '.App-main'
  ].join(',');
  var KNOWN_HREFS = /^\/(follow|hot|column-square|columns|ring-feeds|project-square|fiore\/h5\/vip-web|consult|education\/learning)(?:\/|$)|^https:\/\/zhida\.zhihu\.com/;
  var KNOWN_LABELS = {'热榜': 1, '专栏': 1, '圈子': 1, '直答': 1, '创作': 1, 'AI Works': 1, '盐言故事': 1, '故事': 1, '付费咨询': 1, '知学堂': 1, '推荐': 1};

  function isVisible(el) {
    if (!el || !el.isConnected) return false;
    var st = getComputedStyle(el);
    if (st.display === 'none' || st.visibility === 'hidden') return false;
    var r = el.getBoundingClientRect();
    return r.width > 1 && r.height > 1;
  }

  function findMainReference() {
    var list = document.querySelectorAll(MAIN_SELECTORS);
    for (var i = 0; i < list.length; i++) {
      if (isVisible(list[i])) return list[i];
    }
    return list[0] || null;
  }

  function looksLikeLeftRail(el, mainRef) {
    if (!el || el.tagName === 'HTML' || (el.closest && el.closest('header, [role="banner"], [role="dialog"], article, main, [role="main"]'))) {
      return false;
    }
    if (el.matches('.GlobalLeftSideBar, [data-za-detail-view-path-module="LeftSideBar"], aside[class*="LeftSideBar"], [class*="GlobalLeftSideBar"]')) {
      return true;
    }
    if (el.tagName !== 'ASIDE' && !el.querySelector('nav')) return false;
    var cssW = parseFloat(getComputedStyle(el).width);
    if (cssW > 380 || el.getBoundingClientRect().width > 380 * zNow() * 1.2) return false;
    var links = el.querySelectorAll('a[href]');
    var score = 0;
    for (var i = 0; i < links.length; i++) {
      var href = links[i].getAttribute('href') || '';
      var txt = (links[i].innerText || links[i].textContent || '').trim();
      if (KNOWN_HREFS.test(href) || KNOWN_LABELS[txt]) score++;
    }
    if (score < 2) return false;
    if (mainRef) {
      var r = el.getBoundingClientRect();
      var mr = mainRef.getBoundingClientRect();
      if (r.width > 0 && mr.width > 0 && r.left + r.width / 2 >= mr.left + mr.width / 2) return false;
    }
    return true;
  }

  var MARK_ATTRS = [
    'data-reader-zhihu-shell',
    'data-reader-zhihu-main-shell',
    'data-reader-zhihu-rail-slot',
    'data-reader-zhihu-rail',
    'data-reader-zhihu-shell-spacer'
  ];
  var boundShell = null, boundMainShell = null, boundSlot = null;

  function clearMarks() {
    var selector = MARK_ATTRS.map(function(a) { return '[' + a + ']'; }).join(',');
    var nodes = document.querySelectorAll(selector);
    for (var i = 0; i < nodes.length; i++) {
      for (var j = 0; j < MARK_ATTRS.length; j++) nodes[i].removeAttribute(MARK_ATTRS[j]);
    }
    boundShell = boundMainShell = boundSlot = null;
  }

  function bindShell(rail, mainRef) {
    if (!mainRef) {
      rail.setAttribute('data-reader-zhihu-rail', '1');
      return false;
    }
    var node = rail;
    for (var depth = 0; node && node !== document.body && depth < 10; depth++, node = node.parentElement) {
      var parent = node.parentElement;
      if (!parent) break;
      var st;
      try { st = getComputedStyle(parent); } catch (e) { continue; }
      if (st.display.indexOf('flex') === -1 && st.display.indexOf('grid') === -1) continue;
      if (st.flexDirection.indexOf('column') !== -1) continue;
      var railBranch = null, mainBranch = null;
      var children = parent.children;
      for (var i = 0; i < children.length; i++) {
        var c = children[i];
        if (c === node || c.contains(node)) railBranch = c;
        if (c === mainRef || c.contains(mainRef)) mainBranch = c;
      }
      if (!railBranch || !mainBranch || railBranch === mainBranch) continue;
      if (boundShell && boundShell !== parent) clearMarks();
      boundShell = parent;
      boundMainShell = mainBranch;
      boundSlot = railBranch;
      parent.setAttribute('data-reader-zhihu-shell', '1');
      railBranch.setAttribute('data-reader-zhihu-rail-slot', '1');
      rail.setAttribute('data-reader-zhihu-rail', '1');
      mainBranch.setAttribute('data-reader-zhihu-main-shell', '1');
      for (var j = 0; j < children.length; j++) {
        var ch = children[j];
        if (ch === mainBranch || ch === railBranch) continue;
        if (ch.children.length === 0 && !(ch.textContent || '').trim()) {
          ch.setAttribute('data-reader-zhihu-shell-spacer', '1');
        }
      }
      return true;
    }
    rail.setAttribute('data-reader-zhihu-rail', '1');
    return false;
  }

  function findRail(mainRef) {
    var candidates = document.querySelectorAll('aside, .GlobalLeftSideBar, [data-za-detail-view-path-module="LeftSideBar"], [class*="GlobalLeftSideBar"]');
    for (var i = 0; i < candidates.length; i++) {
      var c = candidates[i];
      if (c.hasAttribute('data-reader-zhihu-rail') || looksLikeLeftRail(c, mainRef)) return c;
    }
    return null;
  }

  function scan() {
    if (!isZhihuDocument()) return;
    ensureStyle();
    root.classList.add('reader-zhihu-active');
    updateColWidth();
    var mainRef = findMainReference();
    if (boundShell && (!boundShell.isConnected || !boundMainShell || !boundMainShell.isConnected)) {
      clearMarks();
    }
    var rail = findRail(mainRef);
    if (!rail) return;
    // 轨道被 React 重建到新节点、或当前还未绑定外壳时重新绑定
    if (!boundSlot || !boundSlot.isConnected || !boundSlot.contains(rail)) {
      if (boundShell) clearMarks();
      bindShell(rail, mainRef);
    }
  }

  function isZhihuDocument() {
    return /(^|\.)zhihu\.com$/.test(location.hostname);
  }

  var scanTimer = null;
  function scheduleScan() {
    if (scanTimer) return;
    scanTimer = setTimeout(function() {
      scanTimer = null;
      scan();
      lockHorizontal();
    }, 120);
  }

  window.addEventListener('scroll', lockHorizontal, {passive: true});
  window.addEventListener('resize', scheduleScan, {passive: true});
  window.addEventListener('popstate', scheduleScan);

  var lastHref = location.href;
  setInterval(function() {
    if (location.href !== lastHref) {
      lastHref = location.href;
      scheduleScan();
    }
    updateColWidth();
    lockHorizontal();
  }, 1000);

  new MutationObserver(function() { updateColWidth(); })
    .observe(root, {attributes: true, attributeFilter: ['style', 'data-zoom', 'class']});

  function startBodyObs() {
    if (!document.body) { setTimeout(startBodyObs, 100); return; }
    new MutationObserver(function(muts) {
      for (var i = 0; i < muts.length; i++) {
        if (muts[i].addedNodes && muts[i].addedNodes.length) {
          scheduleScan();
          return;
        }
      }
    }).observe(document.body, {childList: true, subtree: true});
  }
  startBodyObs();

  window.__updateZhihuLayout__ = function() { updateColWidth(); lockHorizontal(); scan(); };
  window.__readerZhihuRouteChanged__ = function() {
    lastHref = location.href;
    scheduleScan();
  };
  ensureStyle();
  scan();
})();
''';
