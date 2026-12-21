const fs = require('fs');
const path = require('path');

const EXTENSION_DIR = path.join(__dirname, '../extension');
const CONTENT_SCRIPT = path.join(EXTENSION_DIR, 'content.js');
const TURNDOWN_SCRIPT = path.join(EXTENSION_DIR, 'libs/turndown.js');
const READABILITY_SCRIPT = path.join(EXTENSION_DIR, 'libs/readability.js');

function loadContentScriptListener() {
  let listener = null;
  global.chrome.runtime = {
    onMessage: {
      addListener: jest.fn((fn) => {
        listener = fn;
      }),
      removeListener: jest.fn()
    },
    sendMessage: jest.fn()
  };

  if (typeof window.TurndownService === 'undefined') {
    window.eval(fs.readFileSync(TURNDOWN_SCRIPT, 'utf8'));
  }
  if (typeof window.Readability === 'undefined') {
    window.eval(fs.readFileSync(READABILITY_SCRIPT, 'utf8'));
  }

  jest.isolateModules(() => {
    require(CONTENT_SCRIPT);
  });

  return listener;
}

function runConvert(listener, settings = {}) {
  return new Promise((resolve) => {
    listener(
      {
        action: 'convertToMarkdown',
        settings: {
          contentScope: 'fullPage',
          preserveTables: true,
          includeImages: true,
          includeTitle: false,
          includeLinks: true,
          includeMetadata: false,
          debugMode: false,
          triggerLazyLoading: false,
          captureCrossOriginIframes: false,
          ...settings
        }
      },
      {},
      resolve
    );
  });
}

describe('iframe extraction (PR 1)', () => {
  afterEach(() => {
    document.body.innerHTML = '';
    jest.restoreAllMocks();
  });

  it('extracts sandboxed srcdoc iframe content via DOMParser without looping and strips scripts/handlers', async () => {
    document.body.innerHTML = `
      <main>
        <h1>Host Page</h1>
        <iframe id="sandboxed" sandbox title="Sandboxed Frame"></iframe>
      </main>
    `;

    const iframe = document.getElementById('sandboxed');
    iframe.setAttribute(
      'srcdoc',
      '<style>body{color:red}</style><script>window.evil=1;</script>' +
      '<h2 onclick="alert(1)">Sandboxed Heading</h2>' +
      '<p>This sandboxed srcdoc content is long enough to be extracted cleanly by LLMFeeder.</p>'
    );

    // Simulate an opaque sandbox origin blocking contentWindow.document
    Object.defineProperty(iframe, 'contentWindow', {
      configurable: true,
      get() {
        return {
          get document() {
            throw new DOMException('Blocked by sandbox', 'SecurityError');
          }
        };
      }
    });

    const listener = loadContentScriptListener();
    const response = await runConvert(listener);

    expect(response.success).toBe(true);
    expect(response.markdown).toContain('Sandboxed Heading');
    expect(response.markdown).toContain('This sandboxed srcdoc content is long enough');
    expect(response.markdown).not.toContain('window.evil');
    expect(response.markdown).not.toContain('color:red');
    expect(response.markdown).not.toContain('onclick');
  });

  it('skips hidden 0x0 and display:none iframes without srcdoc', async () => {
    document.body.innerHTML = `
      <main>
        <p>Main visible page content that should remain in the converted markdown output.</p>
        <iframe id="zero" src="https://tracker.example.com/pixel"></iframe>
        <iframe id="hidden" src="https://tracker.example.com/hidden" style="display: none;"></iframe>
      </main>
    `;

    const zero = document.getElementById('zero');
    zero.getBoundingClientRect = () => ({ width: 0, height: 0, top: 0, left: 0, right: 0, bottom: 0 });

    const hidden = document.getElementById('hidden');
    hidden.getBoundingClientRect = () => ({ width: 100, height: 100, top: 0, left: 0, right: 100, bottom: 100 });

    const listener = loadContentScriptListener();
    const response = await runConvert(listener);

    expect(response.success).toBe(true);
    expect(response.markdown).toContain('Main visible page content');
    // Neither skipped tracking iframe should trigger a cross-origin warning
    expect(response.markdown).not.toContain('cross-origin iframe(s)');
  });
});
