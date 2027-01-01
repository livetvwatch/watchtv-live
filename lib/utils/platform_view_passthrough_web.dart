import 'dart:async';
import 'dart:html' as html;

bool _installed = false;
final Set<html.Node> _observedRoots = <html.Node>{};
Timer? _rescanTimer;

void enablePlatformViewTapPassthrough() {
  if (_installed) return;
  _installed = true;
  _observe(html.document);
  _scheduleRescan();
}

void _scheduleRescan() {
  if (_rescanTimer?.isActive ?? false) return;
  _rescanTimer = Timer(const Duration(milliseconds: 50), _rescan);
}

void _observe(html.Node root) {
  if (!_observedRoots.add(root)) return;
  if (!html.MutationObserver.supported) return;
  html.MutationObserver((_, __) => _scheduleRescan())
      .observe(root, childList: true, subtree: true);
}

void _rescan() {
  _scan(html.document);
}

void _scan(html.Node node) {
  if (node is html.Element) {
    final tag = node.localName;
    if (tag == 'flt-platform-view-slot' ||
        tag == 'flt-platform-view' ||
        tag == 'video' ||
        tag == 'iframe') {
      node.style.pointerEvents = 'none';
    }
    final shadow = node.shadowRoot;
    if (shadow != null) {
      _observe(shadow);
      _scan(shadow);
    }
  }
  final children = node.childNodes;
  for (var i = 0; i < children.length; i++) {
    _scan(children[i]);
  }
}
