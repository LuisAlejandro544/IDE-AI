/**
 * Pruebas unitarias básicas para el módulo src/hello.ts usando node:test.
 */
import test from 'node:test';
import assert from 'node:assert/strict';
import { getHelloInfo } from './hello';

test('getHelloInfo returns Hello World greeting and mobile stack', () => {
  const info = getHelloInfo();
  assert.equal(info.greeting, 'Hello World');
  assert.match(info.targetStack, /Flutter 3\.50\.2/);
  assert.match(info.targetStack, /Rust 1\.100\.1/);
  assert.equal(info.mobileDirectory, 'mobile_app/');
});
