/**
 * Propósito del módulo:
 * Provee el mensaje inicial "Hello World" y metadatos básicos del entorno móvil
 * para mantener el punto de entrada web ligero mientras la aplicación real vive en mobile_app/.
 */
export interface HelloInfo {
  greeting: string;
  targetStack: string;
  mobileDirectory: string;
}

export function getHelloInfo(): HelloInfo {
  return {
    greeting: 'Hello World',
    targetStack: 'Flutter 3.50.2 · Dart 3.14.2 · Rust 1.100.1',
    mobileDirectory: 'mobile_app/',
  };
}
