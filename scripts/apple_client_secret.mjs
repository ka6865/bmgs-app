#!/usr/bin/env node
// Supabase Apple Provider용 OAuth client secret(JWT) 생성. Apple 상한이 6개월이라 만료 전에 다시 실행한다.
// 사용: node scripts/apple_client_secret.mjs  → JWT는 stdout, 만료일은 stderr
import { createPrivateKey, sign } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { homedir } from 'node:os';

const teamId = process.env.APPLE_TEAM_ID ?? '5GWA9MF48H';
const keyId = process.env.APPLE_KEY_ID ?? '8NNJ8ZRNF6';
const clientId = process.env.APPLE_SERVICES_ID ?? 'kr.bgms.web';
const keyPath = process.env.APPLE_P8_PATH ?? `${homedir()}/.config/bgms/apple/AuthKey_${keyId}.p8`;

const now = Math.floor(Date.now() / 1000);
const exp = now + 180 * 24 * 3600 - 3600; // 15777000초 상한보다 약간 짧게
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const input = `${b64({ alg: 'ES256', kid: keyId })}.${b64({
  iss: teamId, iat: now, exp, aud: 'https://appleid.apple.com', sub: clientId,
})}`;
const sig = sign('sha256', Buffer.from(input), {
  key: createPrivateKey(readFileSync(keyPath)), dsaEncoding: 'ieee-p1363',
}).toString('base64url');

process.stdout.write(`${input}.${sig}\n`);
console.error(`만료: ${new Date(exp * 1000).toISOString()} (이 날짜 전에 재생성 후 Supabase에 다시 저장)`);
