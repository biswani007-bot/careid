import { EXPECTED_PUBLIC_STATE_MESSAGES } from './fixtures';

export type PublicPageState =
  | 'LOCAL_BLOCKED'
  | 'ACTIVE'
  | 'EXPIRED'
  | 'REVOKED'
  | 'DISABLED'
  | 'INVALID'
  | 'UNAVAILABLE';

export function assertMobileViewport(html: string): void {
  const hasViewport =
    /<meta\b[^>]*name=["']viewport["'][^>]*width=device-width/i.test(html) ||
    /<meta\b[^>]*width=device-width[^>]*name=["']viewport["']/i.test(html);
  if (!hasViewport) {
    throw new Error('Public QR HTML missing mobile viewport meta tag (width=device-width)');
  }
}

export function assertNoAuthPrompts(html: string): void {
  const forbiddenPatterns: Array<[string, RegExp]> = [
    ['password input', /<input[^>]+type=["']password["']/i],
    ['OTP prompt', /\b(enter|verify)\s+(your\s+)?otp\b/i],
    ['login prompt', /\b(sign\s*in|log\s*in)\s+to\s+view\b/i],
    ['doctor verification gate', /\bdoctor\s+verification\s+required\b/i],
    ['app install gate', /\binstall\s+(the\s+)?careid\s+app\s+to\s+view\b/i],
    ['access request gate', /\brequest\s+access\s+approval\b/i],
  ];
  for (const [label, pattern] of forbiddenPatterns) {
    if (pattern.test(html)) {
      throw new Error(`Public QR HTML illegally contains auth/access gate (${label})`);
    }
  }
}

export function assertNoUnescapedXss(html: string, rawPayloads: string[] = []): void {
  if (/<script\b[^>]*>[\s\S]*alert\(/i.test(html) || /<img\b[^>]*onerror=/i.test(html)) {
    throw new Error('Public QR HTML contains unescaped XSS vector');
  }
  for (const raw of rawPayloads) {
    if (raw && html.includes(raw)) {
      throw new Error(`Public QR HTML reflected raw unescaped XSS payload: ${raw}`);
    }
  }
}

export function assertNoPrivateLeak(html: string, forbiddenValues: string[]): void {
  const lowerHtml = html.toLowerCase();
  for (const val of forbiddenValues) {
    const trimmed = String(val || '').trim();
    if (!trimmed) continue;
    if (lowerHtml.includes(trimmed.toLowerCase())) {
      throw new Error(`Public QR HTML leaked forbidden private value: '${trimmed}'`);
    }
  }
}

export function assertPublicHtmlState(
  html: string,
  state: PublicPageState,
  options?: {
    expectedVisibleValues?: string[];
    forbiddenValues?: string[];
    expectNotProvidedCount?: number;
    rawXssPayloads?: string[];
  },
): void {
  assertMobileViewport(html);
  assertNoAuthPrompts(html);
  assertNoUnescapedXss(html, options?.rawXssPayloads);

  if (state !== 'ACTIVE') {
    const expectedMessage = EXPECTED_PUBLIC_STATE_MESSAGES[state];
    if (!html.includes(expectedMessage)) {
      throw new Error(
        `Public QR HTML for state '${state}' missing exact required banner: "${expectedMessage}"`,
      );
    }
  } else {
    if (!html.includes('CareID')) {
      throw new Error('Active public QR HTML missing CareID branding');
    }
  }

  for (const visible of options?.expectedVisibleValues || []) {
    if (!html.includes(visible)) {
      throw new Error(`Public QR HTML missing expected disclosed value: '${visible}'`);
    }
  }

  if (options?.forbiddenValues && options.forbiddenValues.length > 0) {
    assertNoPrivateLeak(html, options.forbiddenValues);
  }

  if (options?.expectNotProvidedCount !== undefined) {
    const matches = html.match(/Not provided/g) || [];
    if (matches.length < options.expectNotProvidedCount) {
      throw new Error(
        `Expected at least ${options.expectNotProvidedCount} "Not provided" markers in HTML, found ${matches.length}`,
      );
    }
  }
}
