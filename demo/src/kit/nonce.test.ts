import { describe, expect, it, vi } from 'vitest';

import { challengeNonce } from './nonce';

describe('challengeNonce', () => {
  it('is 32 lowercase hex characters, valid for a SIWE message', () => {
    for (let i = 0; i < 50; i++) expect(challengeNonce()).toMatch(/^[0-9a-f]{32}$/);
  });

  it('does not repeat', () => {
    const seen = new Set(Array.from({ length: 2000 }, () => challengeNonce()));
    expect(seen.size).toBe(2000);
  });

  it('draws from crypto.getRandomValues and never from Math.random', () => {
    const math = vi.spyOn(Math, 'random');
    const crypt = vi.spyOn(crypto, 'getRandomValues');
    challengeNonce();
    expect(crypt).toHaveBeenCalledTimes(1);
    expect(math).not.toHaveBeenCalled();
    math.mockRestore();
    crypt.mockRestore();
  });
});
