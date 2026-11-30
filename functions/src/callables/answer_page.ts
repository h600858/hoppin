import { logger } from "firebase-functions/logger";
import { renderAnswerPage, renderGonePage } from "../dispatch/answer_page";
import { isShortCode } from "../dispatch/short_code";
import { type AnswerLinkDeps, answerByLink, isLinkAction, loadAnswerPage } from "../services/answer_link";

// The HTTP side of the answer page, innhopp.no/s/{code}. Hosting sends
// /s/** here (firebase.json). A plain function of request to response, so
// tests call it without a server; index.ts wraps it in onRequest.
//
//   GET   shows the page. Never changes anything.
//   POST  one button: action=yes|no|no_day|undo, key=<idempotency key>.
//         Then 303 back to the same address, so a reload shows the page
//         instead of sending the answer again.

export interface PageRequest {
  method: string;
  path: string;
  /** The parsed form body for POST. */
  body: unknown;
}

export interface PageResponse {
  status: number;
  headers: Record<string, string>;
  body: string;
}

/**
 * The code is the key to the page, so it must not leak: no referrer to other
 * sites, no caching, no indexing, no framing.
 */
const HEADERS: Readonly<Record<string, string>> = {
  "Content-Type": "text/html; charset=utf-8",
  "Cache-Control": "no-store",
  "Referrer-Policy": "no-referrer",
  "X-Robots-Tag": "noindex",
  "X-Frame-Options": "DENY",
  "X-Content-Type-Options": "nosniff",
  "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'",
};

const PATH = /(?:^|\/)s\/([^/]+)\/?$/;
const KEY = /^[A-Za-z0-9-]{8,128}$/;

function page(status: number, body: string, extra: Record<string, string> = {}): PageResponse {
  return { status, headers: { ...HEADERS, ...extra }, body };
}

const gone = () => page(404, renderGonePage());

export async function handleAnswerPage(request: PageRequest, deps: AnswerLinkDeps): Promise<PageResponse> {
  const code = PATH.exec(request.path)?.[1];
  if (code === undefined || !isShortCode(code)) {
    return gone();
  }

  if (request.method === "POST") {
    const form = (request.body ?? {}) as Record<string, unknown>;
    const { action, key } = form;
    if (!isLinkAction(action) || typeof key !== "string" || !KEY.test(key)) {
      return page(400, renderGonePage());
    }
    const found = await answerByLink(deps, code, action, key);
    if (!found) {
      return gone();
    }
    logger.info("Answer through the SMS link", { action });
    // Relative, so it works behind Hosting and on the function's own address.
    return { status: 303, headers: { ...HEADERS, Location: `./${code}` }, body: "" };
  }

  if (request.method !== "GET" && request.method !== "HEAD") {
    return page(405, renderGonePage(), { Allow: "GET, POST" });
  }
  const view = await loadAnswerPage(deps, code);
  return view === null ? gone() : page(200, renderAnswerPage(view));
}
