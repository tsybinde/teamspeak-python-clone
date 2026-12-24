import { APP_NAME, CONTRACT_VERSION } from '@/config';

export function HomePage() {
  return (
    <main className="app-shell">
      <h1>{APP_NAME}</h1>
      <p>Каркас веб-клиента готов. Голосовые функции и интерфейс появятся в следующих задачах.</p>
      <p className="muted">Версия контракта: {CONTRACT_VERSION}</p>
    </main>
  );
}
