import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it } from 'vitest';
import App from '@/App';

describe('App (smoke)', () => {
  it('рендерит главную страницу с названием и версией контракта', () => {
    render(
      <MemoryRouter initialEntries={['/']}>
        <App />
      </MemoryRouter>,
    );

    expect(screen.getByRole('heading', { level: 1, name: 'Golos' })).toBeInTheDocument();
    expect(screen.getByText(/Версия контракта: 1/)).toBeInTheDocument();
  });
});
