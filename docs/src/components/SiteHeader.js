import React from 'react';
import { useColorMode } from '@docusaurus/theme-common';

const LINKS = [
  ['Components', '/components/'],
  ['Docs', 'https://kairos.io/docs/'],
  ['Source', 'https://github.com/kairos-io/hadron'],
];

function Sun() {
  return (
    <svg aria-hidden="true" width="20" height="20" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
      <circle cx="9" cy="9" r="3.4" />
      <path d="M9 1.5v2M9 14.5v2M1.5 9h2M14.5 9h2M3.7 3.7l1.4 1.4M12.9 12.9l1.4 1.4M3.7 14.3l1.4-1.4M12.9 5.1l1.4-1.4" />
    </svg>
  );
}

function Moon() {
  return (
    <svg aria-hidden="true" width="20" height="20" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round">
      <path d="M15 10.6A6.5 6.5 0 0 1 7.4 3a6.5 6.5 0 1 0 7.6 7.6z" />
    </svg>
  );
}

// One quiet icon for the current theme. Pressing it switches to the other one.
// The first visit follows the system setting (colorMode.respectPrefersColorScheme).
export default function SiteHeader() {
  const { colorMode, setColorMode } = useColorMode();
  const [open, setOpen] = React.useState(false);
  const dark = colorMode === 'dark';

  return (
    <header className="site-header">
      <a href="/" className="site-logo" aria-label="Hadron by Kairos">
        <img className="logo-light" src="/images/hadron-by-kairos-light.svg" alt="Hadron by Kairos" height="72" />
        <img className="logo-dark" src="/images/hadron-by-kairos-dark.svg" alt="" aria-hidden="true" height="72" />
      </a>
      <div className="site-header-right">
        <nav className="site-links" aria-label="Main">
          {LINKS.map(([label, href]) => (
            <a key={label} href={href}>{label}</a>
          ))}
        </nav>
        <button
          type="button"
          className="icon-btn"
          aria-label={dark ? 'Switch to light theme' : 'Switch to dark theme'}
          onClick={() => setColorMode(dark ? 'light' : 'dark')}
        >
          {dark ? <Moon /> : <Sun />}
        </button>
        <button
          type="button"
          className="icon-btn site-burger"
          aria-label={open ? 'Close menu' : 'Open menu'}
          aria-expanded={open}
          aria-controls="site-menu"
          onClick={() => setOpen(!open)}
        >
          <svg aria-hidden="true" width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round">
            {open ? <path d="M5 5l12 12M17 5L5 17" /> : <path d="M3 6h16M3 11h16M3 16h16" />}
          </svg>
        </button>
      </div>
      {open && (
        <nav id="site-menu" className="site-menu" aria-label="Menu">
          {LINKS.map(([label, href]) => (
            <a key={label} href={href}>{label}</a>
          ))}
        </nav>
      )}
    </header>
  );
}
