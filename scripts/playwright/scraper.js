const readline = require("readline");
const { chromium, webkit, firefox } = require("playwright");

let browser = null;
let context = null;
let page = null;

// Command queue to ensure sequential execution
const commandQueue = [];
let processing = false;
let stdinClosed = false;

const rl = readline.createInterface({
  input: process.stdin,
  output: process.stdout,
  terminal: false,
});

function respond(id, result) {
  const line = JSON.stringify({ id, result });
  process.stdout.write(line + "\n");
}

function respondError(id, error) {
  const message = error instanceof Error ? error.message : String(error);
  const line = JSON.stringify({ id, error: message });
  process.stdout.write(line + "\n");
}

async function cleanup() {
  if (browser) {
    await browser.close().catch(() => {});
  }
  process.exit(0);
}

async function processQueue() {
  if (processing) return;
  processing = true;

  while (commandQueue.length > 0) {
    const { id, command, args } = commandQueue.shift();
    try {
      const result = await handleCommand(id, command, args);
      respond(id, result);
    } catch (e) {
      respondError(id, e);
    }
  }

  processing = false;

  // If stdin closed while we were processing, clean up now
  if (stdinClosed) {
    cleanup();
  }
}

async function handleCommand(id, command, args) {
  switch (command) {
    case "launch": {
      const headless = args.headless !== false;
      const browserType = args.browser || "chromium";
      const engines = { chromium, webkit, firefox };
      const engine = engines[browserType] || chromium;

      const launchArgs =
        browserType === "chromium"
          ? [
              "--disable-blink-features=AutomationControlled",
              "--disable-features=IsolateOrigins,site-per-process",
              "--no-first-run",
              "--no-default-browser-check",
            ]
          : [];

      browser = await engine.launch({
        headless,
        args: launchArgs,
      });

      context = await browser.newContext({
        userAgent:
          args.user_agent ||
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        viewport: { width: 1920, height: 1080 },
        locale: "en-US",
        timezoneId: "America/Edmonton",
      });

      // Remove navigator.webdriver flag and other automation signals
      await context.addInitScript(() => {
        Object.defineProperty(navigator, "webdriver", {
          get: () => undefined,
        });
        // Realistic plugins array
        Object.defineProperty(navigator, "plugins", {
          get: () => [1, 2, 3, 4, 5],
        });
        // Realistic languages
        Object.defineProperty(navigator, "languages", {
          get: () => ["en-US", "en"],
        });
        // Chrome runtime stub
        window.chrome = { runtime: {} };
      });

      page = await context.newPage();
      return "ok";
    }

    case "navigate": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const timeout = args.timeout || 30000;
      await page.goto(args.url, { waitUntil: "domcontentloaded", timeout });
      return "ok";
    }

    case "wait_for_selector": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const timeout = args.timeout || 10000;
      await page.waitForSelector(args.selector, { timeout });
      return "ok";
    }

    case "query_selector_all": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const elements = await page.$$(args.selector);
      const results = [];
      for (const el of elements) {
        const text = await el.innerText().catch(() => null);
        results.push({ text });
      }
      return results;
    }

    case "get_text": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const element = await page.$(args.selector);
      if (!element) throw new Error(`Selector not found: ${args.selector}`);
      const text = await element.innerText();
      return text;
    }

    case "get_attribute": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const el = await page.$(args.selector);
      if (!el) throw new Error(`Selector not found: ${args.selector}`);
      const value = await el.getAttribute(args.attribute);
      return value;
    }

    case "evaluate": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const result = await page.evaluate(args.expression);
      return result;
    }

    case "screenshot": {
      if (!page) throw new Error("Browser not launched. Call launch first.");
      const opts = {};
      if (args.path) opts.path = args.path;
      if (args.full_page) opts.fullPage = true;
      const buffer = await page.screenshot(opts);
      return args.path ? "ok" : buffer.toString("base64");
    }

    case "close": {
      if (browser) {
        await browser.close();
        browser = null;
        page = null;
      }
      return "ok";
    }

    default:
      throw new Error(`Unknown command: ${command}`);
  }
}

rl.on("line", (line) => {
  let parsed;
  try {
    parsed = JSON.parse(line);
  } catch (e) {
    respondError(null, `Invalid JSON: ${e.message}`);
    return;
  }

  const { id, command, args } = parsed;
  commandQueue.push({ id, command, args: args || {} });
  processQueue();
});

rl.on("close", () => {
  stdinClosed = true;
  // If not processing, clean up immediately
  if (!processing && commandQueue.length === 0) {
    cleanup();
  }
  // Otherwise, processQueue will call cleanup when done
});

process.on("SIGTERM", cleanup);
process.on("SIGINT", cleanup);
