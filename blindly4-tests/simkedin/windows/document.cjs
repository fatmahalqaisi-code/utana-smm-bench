// Keep all child indices unchanged so Blindly4 paths still resolve.
module.exports = function normalizeDocument(tree, base) {
  // Chrome UIA exposes the page as a Document. Leave actual editors alone.
  const roots = [];
  function visit(node) {
    if (node.role === 'AXTextArea' && node.subrole === 'ControlType.Document' &&
        node.identifier === 'RootWebArea' && node.value?.startsWith(base + '/')) {
      roots.push(node);
    }
    for (const child of node.children || []) visit(child);
  }
  visit(tree);
  if (roots.length !== 1) throw Error('Expected one local Chrome document, found ' + roots.length);
  roots[0].role = 'AXWebArea';
};
