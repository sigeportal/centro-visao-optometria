const RICH_TEXT_TAGS = new Set(['B', 'STRONG', 'I', 'EM', 'UL', 'OL', 'LI', 'BR', 'P', 'DIV']);
const DOCUMENT_TAGS = new Set([
  'DIV', 'P', 'BR', 'B', 'STRONG', 'I', 'EM', 'U', 'H1', 'H2', 'H3',
  'UL', 'OL', 'LI', 'TABLE', 'THEAD', 'TBODY', 'TR', 'TH', 'TD', 'SPAN', 'SMALL',
]);
const BLOCKED_TAGS = new Set([
  'SCRIPT', 'STYLE', 'IFRAME', 'OBJECT', 'EMBED', 'APPLET', 'SVG', 'MATH',
  'NOSCRIPT', 'TEMPLATE', 'LINK', 'META', 'BASE', 'FORM', 'INPUT', 'TEXTAREA',
  'SELECT', 'BUTTON',
]);

function escapeText(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
}

function sanitizeWithAllowlist(value, allowedTags, allowDocumentAttrs) {
  const source = String(value ?? '');
  if (typeof document === 'undefined') return escapeText(source);
  if (!source.includes('<')) return escapeText(source);

  const template = document.createElement('template');
  template.innerHTML = source;

  const cleanNode = (node) => {
    if (node.nodeType === Node.TEXT_NODE) return document.createTextNode(node.textContent || '');
    if (node.nodeType !== Node.ELEMENT_NODE) return document.createDocumentFragment();
    if (BLOCKED_TAGS.has(node.tagName)) return document.createDocumentFragment();

    const container = allowedTags.has(node.tagName)
      ? document.createElement(node.tagName.toLowerCase())
      : document.createDocumentFragment();

    if (allowDocumentAttrs && container instanceof Element) {
      Array.from(node.attributes).forEach((attribute) => {
        const name = attribute.name.toLowerCase();
        if ((name === 'colspan' || name === 'rowspan') && /^\d{1,2}$/.test(attribute.value)) {
          container.setAttribute(name, attribute.value);
          return;
        }
        if (name === 'style') {
          const match = attribute.value.match(/text-align\s*:\s*(left|center|right|justify)/i);
          if (match) container.setAttribute('style', `text-align: ${match[1].toLowerCase()}`);
        }
      });
    }

    Array.from(node.childNodes).forEach((child) => container.appendChild(cleanNode(child)));
    return container;
  };

  const sanitized = document.createElement('div');
  Array.from(template.content.childNodes).forEach((child) => sanitized.appendChild(cleanNode(child)));
  return sanitized.innerHTML;
}

export function sanitizeRichTextHtml(value) {
  return sanitizeWithAllowlist(value, RICH_TEXT_TAGS, false);
}

export function sanitizeDocumentHtml(value) {
  return sanitizeWithAllowlist(value, DOCUMENT_TAGS, true);
}
