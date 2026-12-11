/**
 * Punto de entrada web mínimo ("Hello World") solicitado para permitir trabajar
 * en este entorno mientras toda la IDE móvil nativa vive en /mobile_app (Flutter + Dart + Rust).
 */
import { getHelloInfo } from './hello';

export default function App() {
  const info = getHelloInfo();

  return (
    <main className="min-h-screen w-full bg-[#121614] text-[#F4F1EA] flex items-center justify-center p-6">
      <section className="w-full max-w-lg rounded-2xl bg-[#181E1A] border border-[#2A332D] p-8 shadow-xl">
        <p className="text-xs font-medium tracking-wide text-[#F5A623]">
          {info.targetStack}
        </p>
        <h1 className="mt-3 text-4xl font-bold tracking-tight text-[#F4F1EA]">
          {info.greeting}
        </h1>
        <p className="mt-4 text-sm leading-relaxed text-[#B8C4BC]">
          Entorno web mínimo activo. El código fuente completo de la IDE móvil con AI
          está ubicado en <code className="text-[#2ECC71]">{info.mobileDirectory}</code>.
        </p>
      </section>
    </main>
  );
}
