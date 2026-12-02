import React from 'react';
import Head from '@docusaurus/Head';
import Layout from '@theme/Layout';
import SiteHeader from '../components/SiteHeader';
import '../css/landing.css';

const softwareApplicationLdJson = {
  '@context': 'https://schema.org',
  '@type': 'SoftwareApplication',
  name: 'Hadron Linux',
  description:
    'A minimal, upstream-aligned Linux distribution built from scratch using musl, systemd, and vanilla Linux kernels - engineered for secure, predictable cloud and edge deployments.',
  url: 'https://hadron-linux.io',
  applicationCategory: 'OperatingSystem',
  operatingSystem: 'Linux',
  offers: {
    '@type': 'Offer',
    price: '0',
    priceCurrency: 'USD',
  },
  codeRepository: 'https://github.com/kairos-io/hadron',
  keywords: [
    'Linux',
    'operating system',
    'minimal',
    'musl',
    'systemd',
    'cloud',
    'edge computing',
    'secure boot',
    'UKI',
    'USI',
  ],
  featureList: [
    'Core Components - musl, systemd, vanilla kernels',
    'Upstream First - Minimal changes. Maximum compatibility',
    'Independent - Built from scratch. No package manager',
    'Seamless Updates (with Kairos) - A/B upgrade capabilities for zero-downtime operations',
    'Edge & Cloud Ready (with Kairos) - Optimized for both cloud workloads and edge deployments',
  ],
};

const SOURCE = 'https://github.com/kairos-io/hadron';
const TALK = 'https://youtu.be/Y4ciLByxduA';
const TALK_TITLE = 'What Image-Based Systems Taught Us About Linux Distributions';

function Themed({ name, alt, height }) {
  return (
    <>
      <img className="logo-light" src={`/images/${name}-light.svg`} alt={alt} height={height} />
      <img className="logo-dark" src={`/images/${name}-dark.svg`} alt="" aria-hidden="true" height={height} />
    </>
  );
}

export default function Home() {
  return (
    <Layout wrapperClassName="landing-wrapper">
      <Head>
        <title>Hadron Linux</title>
        <meta name="description" content="The foundation for image-based systems." />
        <script type="application/ld+json">{JSON.stringify(softwareApplicationLdJson)}</script>
      </Head>

      <div id="landing-container" data-variant="hadron">
        <SiteHeader />

        <div id="main">
          <section className="lp-hero" aria-label="Hadron">
            <div className="hero-tiles" aria-hidden="true">
              <img src="/images/hero-tiles.svg" alt="" />
            </div>
            <div className="hero-inner">
              <h1>The foundation for image-based systems.</h1>
              <p className="lead">
                A minimal, upstream-aligned Linux built from scratch with musl, systemd and vanilla kernels. No
                package manager. Designed for predictable cloud and edge environments.
              </p>
              <div className="ctas">
                <a className="btn primary" href={SOURCE}>Sources</a>
                <a className="btn secondary" href="/components/">Components</a>
              </div>
            </div>
          </section>

          <section className="section">
            <h2 className="section-title">Small on purpose.</h2>
            <div className="cards">
              <div className="lp-card">
                <div className="lp-card-head"><span className="tile tile-sky" aria-hidden="true" /><h3>Upstream first</h3></div>
                <p>Minimal changes, maximum compatibility with upstream projects.</p>
                <a className="text-link" href={TALK}>Watch the talk →</a>
              </div>
              <div className="lp-card">
                <div className="lp-card-head"><span className="tile tile-blue" aria-hidden="true" /><h3>Built from scratch</h3></div>
                <p>Independent. No package manager, so nothing drifts after build.</p>
                <a className="text-link" href={SOURCE}>See the sources →</a>
              </div>
              <div className="lp-card">
                <div className="lp-card-head"><span className="tile tile-deep" aria-hidden="true" /><h3>Core components</h3></div>
                <p>musl, systemd and vanilla kernels, versioned together.</p>
                <a className="text-link" href="/components/">See all component versions →</a>
              </div>
            </div>
          </section>

          <section className="section pair">
            <div className="panel panel-kairos" data-theme="dark">
              <img src="/images/kairos-dark.svg" alt="Kairos" height="28" />
              <h3>Hadron is designed by the team behind Kairos.</h3>
              <p>
                Kairos is an open source Linux framework that manages the full lifecycle of your machines, from
                installation to upgrades and recovery. It is a Cloud Native Computing Foundation Sandbox Project.
              </p>
              <a className="btn primary" href="https://kairos.io">Explore kairos.io →</a>
            </div>
            <div className="panel panel-sengu">
              <Themed name="sengu" alt="Sengu" height={52} />
              <span className="sengu-tag">Brand new · public preview</span>
              <h3>Linux for people who have other hobbies.</h3>
              <p>
                An opinionated OS built on Hadron, ready to use on your workstation or server. No package manager to
                look after. Sengu is just getting started, so this is a great moment to try it and help shape it.
              </p>
              <a className="btn sengu" href="https://sengu.io">Visit sengu.io →</a>
            </div>
          </section>

          <section className="section talk">
            <div className="talk-copy">
              <span className="mono-label">FOSDEM</span>
              <h2>{TALK_TITLE}</h2>
              <a className="text-link" href={TALK}>Watch on YouTube →</a>
            </div>
            <a className="talk-thumb" href={TALK} aria-label={`Watch the talk: ${TALK_TITLE}`}>
              <img src="/images/fosdem-talk.jpg" alt="" loading="lazy" />
              <svg aria-hidden="true" width="72" height="72" viewBox="0 0 72 72">
                <circle cx="36" cy="36" r="36" className="play-bg" />
                <polygon points="28,21 53,36 28,51" className="play-fg" />
              </svg>
            </a>
          </section>

          <section className="section">
            <div className="about">
              <div className="about-logo"><Themed name="hadron-by-spectro" alt="Hadron by Spectro Cloud" height={200} /></div>
              <div className="about-copy">
                <h2>About Spectro Cloud</h2>
                <p>
                  Spectro Cloud helps platform teams and cloud providers modernize and manage infrastructure for the
                  AI era without adding more tools or operational complexity.
                </p>
                <a className="text-link" href="https://spectrocloud.io">Visit spectrocloud.io →</a>
              </div>
            </div>
          </section>
        </div>

        <footer className="site-footer" data-theme="dark">
          <div className="footer-left">
            <img src="/images/hadron-by-kairos-dark.svg" alt="Hadron by Kairos" height="64" />
            <span>Engineered by the Kairos team · ships with every Kairos release</span>
          </div>
          <div className="footer-links">
            <a href={SOURCE}>GitHub</a>
            <a href="https://kairos.io/docs/">Docs</a>
            <a href="https://kairos.io">kairos.io</a>
          </div>
        </footer>
      </div>
    </Layout>
  );
}
