/**
 * Sign-in challenge nonce: 128 random bits from the Web Crypto CSPRNG, as 32
 * hex characters (valid for EIP-4361, which wants at least 8 alphanumerics).
 * The nonce is also the key the server uses to look up and consume a pending
 * challenge, so it must not be predictable. viem's generateSiweNonce fills
 * its buffer from Math.random, which is why this module exists.
 */
export function challengeNonce(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}
