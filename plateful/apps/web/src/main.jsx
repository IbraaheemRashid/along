import React, { useEffect, useMemo, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import {
  createDoseLog,
  doseStatuses,
  injectionSites,
  samplePreviewSlots,
  saveDoseLog,
  summarizeProtocol,
  todayKey,
} from './model.mjs';
import { LEGAL_ROUTES, resolveRoute, routePath, routeTitle } from './routes.mjs';
import { legalDocuments, SUPPORT_EMAIL } from './legalContent.mjs';
import { joinWaitlist, waitlistConfiguration } from './waitlist.mjs';
import './style.css';

const BASE_URL = (import.meta.env && import.meta.env.BASE_URL) || '/';
const demoOnly = new URLSearchParams(window.location.search).get('demo') === '1';

const iconPaths = {
  arrow: 'M5 12h14m-6-6 6 6-6 6',
  back: 'M19 12H5m6 6-6-6 6-6',
  book: 'M4 5.5A2.5 2.5 0 0 1 6.5 3H20v18H6.5A2.5 2.5 0 0 1 4 18.5v-13ZM8 7h8M8 11h6',
  calendar: 'M8 2v4m8-4v4M3 10h18M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z',
  check: 'm5 12 4 4L19 6',
  clock: 'M12 6v6l4 2m6-2a10 10 0 1 1-20 0 10 10 0 0 1 20 0Z',
  shield: 'M12 3 4 7v5c0 5 3.5 8.5 8 9.5 4.5-1 8-4.5 8-9.5V7l-8-4Z',
  vault: 'M3 7h18v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7Zm0 0 2-4h14l2 4M9 12h6',
  pin: 'M12 21s-6-5.2-6-10a6 6 0 1 1 12 0c0 4.8-6 10-6 10Zm0-8a2 2 0 1 0 0-4 2 2 0 0 0 0 4Z',
};

function Icon({ name, size = 18 }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.7"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d={iconPaths[name] || iconPaths.book} />
    </svg>
  );
}

function Brand({ small = false, onNavigate }) {
  const handleClick = e => {
    if (!onNavigate) return;
    e.preventDefault();
    onNavigate('home');
  };
  return (
    <a
      className={`brand ${small ? 'brand-small' : ''}`}
      href={routePath('home', BASE_URL)}
      onClick={handleClick}
      aria-label="Along home"
    >
      <span className="brand-mark">
        <Icon name="book" size={small ? 16 : 20} />
      </span>
      along<span className="brand-dot">.</span>
    </a>
  );
}

function DaybookPreview() {
  const [tab, setTab] = useState('today');
  const [peptide, setPeptide] = useState('');
  const [amount, setAmount] = useState('');
  const [status, setStatus] = useState('taken');
  const [site, setSite] = useState('');
  const [note, setNote] = useState('');
  const [editingId, setEditingId] = useState('');
  const [entries, setEntries] = useState([]);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const [resetOpen, setResetOpen] = useState(false);

  const today = todayKey();
  const summary = useMemo(() => summarizeProtocol(entries, today), [entries, today]);

  const submit = e => {
    e.preventDefault();
    try {
      const entry = createDoseLog({
        id: editingId || `${today}:${peptide.trim().toLowerCase()}:${entries.length + 1}`,
        date: today,
        peptide,
        amount,
        status,
        site,
        note,
      });
      setEntries(prev => saveDoseLog(prev, entry));
      setEditingId('');
      setPeptide('');
      setAmount('');
      setSite('');
      setNote('');
      setStatus('taken');
      setError('');
      setMessage('Dose entry saved to this local preview.');
      setTab('history');
    } catch (err) {
      setError(err.message);
    }
  };

  const editEntry = entry => {
    setEditingId(entry.id);
    setPeptide(entry.peptide);
    setAmount(entry.amount);
    setStatus(entry.status);
    setSite(entry.site);
    setNote(entry.note);
    setError('');
    setTab('today');
  };

  const reset = () => {
    setEntries([]);
    setEditingId('');
    setPeptide('');
    setAmount('');
    setStatus('taken');
    setSite('');
    setNote('');
    setError('');
    setResetOpen(false);
    setTab('today');
    setMessage('Preview cleared.');
  };

  return (
    <div className={`app-demo ${demoOnly ? 'full-demo' : ''}`} id="preview">
      <div className="phone-top">
        <span>9:41</span>
        <span className="phone-notch" />
        <span aria-hidden="true">5G · 100%</span>
      </div>
      <header className="app-header">
        <Brand small />
        <span className="prototype-label">SAMPLE PREVIEW</span>
      </header>
      <main className="app-body">
        {tab === 'today' ? (
          <>
            <div className="daybook-sheet-head">
              <div>
                <p className="eyebrow">TODAY · {today}</p>
                <h2>Today’s log</h2>
              </div>
              <div className="day-ring" aria-label={`${summary.takenToday} doses logged today`}>
                <strong>{summary.takenToday}</strong>
                <span>logged</span>
              </div>
            </div>

            <div className="sample-banner" role="note">
              <strong>Sample layout.</strong> Enter your own compound and amount verbatim — Along never suggests doses or schedules.
            </div>

            <form onSubmit={submit} className="protocol-form">
              <div className="form-heading">
                <h3>{editingId ? 'Edit dose entry' : 'Record a dose'}</h3>
                <span>IN-MEMORY ONLY</span>
              </div>

              <label className="field-label" htmlFor="preview-peptide">
                Compound name <span>Required</span>
              </label>
              <input
                id="preview-peptide"
                className="text-input"
                type="text"
                maxLength={60}
                value={peptide}
                onChange={e => setPeptide(e.target.value)}
                placeholder="Enter your own compound name"
              />

              <label className="field-label" htmlFor="preview-amount">
                Amount (as you track it) <span>Optional</span>
              </label>
              <input
                id="preview-amount"
                className="text-input"
                type="text"
                maxLength={40}
                value={amount}
                onChange={e => setAmount(e.target.value)}
                placeholder="Stored verbatim, e.g. your note"
              />

              <fieldset>
                <legend>Status</legend>
                <div className="status-options">
                  {doseStatuses.map(value => (
                    <button
                      key={value}
                      type="button"
                      className={status === value ? 'selected' : ''}
                      aria-pressed={status === value}
                      onClick={() => setStatus(value)}
                    >
                      {value === 'taken' ? 'Taken' : 'Skipped'}
                    </button>
                  ))}
                </div>
              </fieldset>

              <label className="field-label" htmlFor="preview-site">
                Injection site <span>Optional</span>
              </label>
              <select
                id="preview-site"
                className="text-input"
                value={site}
                onChange={e => setSite(e.target.value)}
              >
                <option value="">Not recorded</option>
                {injectionSites.map(option => (
                  <option key={option} value={option}>
                    {option}
                  </option>
                ))}
              </select>

              <label className="field-label" htmlFor="preview-note">
                Note <span>Optional</span>
              </label>
              <textarea
                id="preview-note"
                value={note}
                onChange={e => setNote(e.target.value)}
                maxLength={500}
                rows={2}
                placeholder="Timing, site comfort, or anything to remember."
              />
              <div className="note-counter">{note.length}/500</div>

              <button
                className="button button-primary"
                type="submit"
                disabled={!peptide.trim()}
              >
                {editingId ? 'Update dose entry' : 'Save to preview'} <Icon name="arrow" size={16} />
              </button>
              {error && (
                <p className="form-error" role="alert">
                  {error}
                </p>
              )}
              <p className="demo-privacy">Local preview · clears on refresh · nothing is sent</p>
            </form>
          </>
        ) : (
          <section className="history-view">
            <div className="daybook-sheet-head">
              <div>
                <p className="eyebrow">PROTOCOL LOG</p>
                <h2>History &amp; sites</h2>
              </div>
              <span className="pill-count">{summary.totalPersonalLogs} logged</span>
            </div>

            <div className="history-metrics">
              <div>
                <strong>{summary.takenToday}</strong>
                <span>Taken today</span>
              </div>
              <div>
                <strong>{summary.skippedToday}</strong>
                <span>Skipped</span>
              </div>
              <div>
                <strong>{summary.sitesRecorded}</strong>
                <span>Sites noted</span>
              </div>
            </div>

            {entries.length > 0 ? (
              <div className="log-list">
                {entries.map(entry => (
                  <article className="journal-entry" key={entry.id}>
                    <div className="entry-head">
                      <div>
                        <strong>{entry.peptide}</strong>
                        <small>
                          {entry.date === today ? 'Today' : entry.date} · {entry.status}
                          {entry.amount ? ` · ${entry.amount}` : ''}
                        </small>
                      </div>
                      <button
                        type="button"
                        className="text-button"
                        onClick={() => editEntry(entry)}
                      >
                        Edit
                      </button>
                    </div>
                    {entry.site && (
                      <div className="entry-tags">
                        <span>
                          <Icon name="pin" size={12} /> {entry.site}
                        </span>
                        <span className="local-tag">LOCAL</span>
                      </div>
                    )}
                    {!entry.site && (
                      <div className="entry-tags">
                        <span className="local-tag">LOCAL</span>
                      </div>
                    )}
                    {entry.note && <p className="entry-note">{entry.note}</p>}
                  </article>
                ))}
              </div>
            ) : (
              <div className="empty-state">
                <Icon name="book" size={24} />
                <h4>No preview entries yet.</h4>
                <p>
                  Unlogged days stay neutral — never failures or broken streaks. Add a dose entry in
                  Today to see how your log appears.
                </p>
                <div className="sample-slots" aria-label="Illustrative sample schedule">
                  {samplePreviewSlots.map(slot => (
                    <div className="sample-slot" key={slot.id}>
                      <span>{slot.peptide}</span>
                      <small>{slot.timeLabel} · SAMPLE</small>
                    </div>
                  ))}
                </div>
                <button
                  type="button"
                  className="button button-primary"
                  onClick={() => setTab('today')}
                >
                  Record a preview entry <Icon name="arrow" size={15} />
                </button>
              </div>
            )}

            <div className="vault-note">
              <strong>Manual Vault in iOS:</strong> Track vials (unmixed, mixed, used up) and bac
              water bottles strictly as you enter them. Never auto-deducts or computes concentration.
            </div>

            <p className="demo-privacy">
              Entries exist only in this tab’s memory and clear on refresh.
            </p>
            <button
              type="button"
              className="text-button reset-button"
              onClick={() => setResetOpen(true)}
            >
              Reset preview
            </button>
            {resetOpen && (
              <div className="reset-confirm" role="group" aria-label="Confirm reset">
                <p>Clear the entries in this preview?</p>
                <button type="button" onClick={reset}>
                  Clear entries
                </button>
                <button type="button" onClick={() => setResetOpen(false)}>
                  Keep them
                </button>
              </div>
            )}
          </section>
        )}
        <p role="status" aria-live="polite" className="sr-only">
          {message}
        </p>
      </main>

      <nav className="app-tabs" aria-label="App preview navigation">
        {[
          ['today', 'calendar', 'Today'],
          ['history', 'book', 'History'],
        ].map(([key, icon, label]) => (
          <button
            key={key}
            type="button"
            className={tab === key ? 'active' : ''}
            onClick={() => setTab(key)}
            aria-current={tab === key ? 'page' : undefined}
          >
            <Icon name={icon} size={20} />
            {label}
          </button>
        ))}
      </nav>
    </div>
  );
}

function LegalPage({ route, onNavigate }) {
  const doc = legalDocuments[route];
  if (!doc) return null;

  return (
    <div className="site-shell legal-shell">
      <header className="site-header">
        <Brand onNavigate={onNavigate} />
        <nav aria-label="Main navigation">
          <a
            href={routePath('home', BASE_URL)}
            onClick={e => {
              e.preventDefault();
              onNavigate('home');
            }}
          >
            Home
          </a>
          <a
            href={routePath('support', BASE_URL)}
            className={route === 'support' ? 'nav-active' : ''}
            onClick={e => {
              e.preventDefault();
              onNavigate('support');
            }}
          >
            Support
          </a>
        </nav>
      </header>

      <main className="legal-main">
        <a
          className="back-link"
          href={routePath('home', BASE_URL)}
          onClick={e => {
            e.preventDefault();
            onNavigate('home');
          }}
        >
          <Icon name="back" size={16} /> Back to Along
        </a>

        <article className="legal-card">
          <p className="eyebrow">{doc.eyebrow}</p>
          <h1>{doc.title}</h1>
          <p className="legal-meta">Effective: {doc.updated}</p>
          <p className="legal-lead">{doc.lead}</p>

          <div className="legal-sections">
            {doc.sections.map(section => (
              <section key={section.heading}>
                <h2>{section.heading}</h2>
                {section.paragraphs.map((text, index) => (
                  <p key={index}>{text}</p>
                ))}
              </section>
            ))}
          </div>

          <div className="legal-crosslinks" aria-label="Legal and support pages">
            {LEGAL_ROUTES.map(target => (
              <a
                key={target}
                href={routePath(target, BASE_URL)}
                className={target === route ? 'active' : ''}
                onClick={e => {
                  e.preventDefault();
                  onNavigate(target);
                }}
              >
                {target === 'privacy'
                  ? 'Privacy Policy'
                  : target === 'terms'
                    ? 'Terms of Service'
                    : target === 'eula'
                      ? 'EULA'
                      : 'Support'}
              </a>
            ))}
          </div>
        </article>
      </main>

      <SiteFooter onNavigate={onNavigate} />
    </div>
  );
}

function SiteFooter({ onNavigate }) {
  const link = (route, label) => (
    <a
      href={routePath(route, BASE_URL)}
      onClick={e => {
        e.preventDefault();
        onNavigate(route);
      }}
    >
      {label}
    </a>
  );
  return (
    <footer className="site-footer">
      <div className="footer-brand">
        <Brand small onNavigate={onNavigate} />
        <span>Your first peptide protocol, without the spreadsheet.</span>
      </div>
      <nav className="footer-links" aria-label="Legal and support links">
        {link('privacy', 'Privacy')}
        {link('terms', 'Terms')}
        {link('eula', 'EULA')}
        {link('support', 'Support')}
      </nav>
    </footer>
  );
}

function LandingPage({ onNavigate }) {
  return (
    <>
      <div className="site-shell" id="top">
        <header className="site-header">
          <Brand onNavigate={onNavigate} />
          <nav aria-label="Main navigation">
            <a href="#how-it-works">How it works</a>
            <a
              href={routePath('support', BASE_URL)}
              onClick={e => {
                e.preventDefault();
                onNavigate('support');
              }}
            >
              Support
            </a>
            <a className="nav-cta" href="#early-access">
              Early access <Icon name="arrow" size={15} />
            </a>
          </nav>
        </header>

        <section className="hero">
          <div className="hero-copy">
            <div className="status-pill">
              <span />
              FIRST PEPTIDE PROTOCOL TRACKER · IPHONE
            </div>
            <h1>
              Your protocol,
              <br />
              every dose,
              <br />
              <em>in one calm place.</em>
            </h1>
            <p>
              Built for adults starting or managing their own peptide routine. Keep schedules,
              one-tap logs, injection sites, reminders, and manual Vault supplies organized without
              clutter or guesswork.
            </p>
            <div className="hero-actions">
              <a className="button button-primary hero-cta" href="#preview">
                Try the preview <Icon name="arrow" size={16} />
              </a>
            </div>
            <div className="hero-footnote">
              <span className="badge-circle">
                <Icon name="shield" size={19} />
              </span>
              <span>
                Supporting record-keeping tool only.
                <br />
                <strong>Along never sells, recommends, or prescribes peptides.</strong>
              </span>
            </div>
          </div>

          <div className="hero-preview">
            <div className="floating-note">interactive sample · clears on refresh</div>
            <DaybookPreview />
            <p className="demo-annotation">
              <span />
              In-memory browser preview · zero storage or tracking
            </p>
          </div>
        </section>
      </div>

      <section className="how-section" id="how-it-works">
        <div className="section-heading">
          <p className="eyebrow">FOUR TABS · ONE NOTEBOOK</p>
          <h2>Designed like paper.<br />Built for real routines.</h2>
          <p>
            Every number and schedule in Along comes from you. Unlogged days stay blank — never
            penalized as failed streaks.
          </p>
        </div>

        <div className="steps-grid">
          <article>
            <div className="feature-badge">
              <Icon name="calendar" size={24} />
            </div>
            <span className="step-number">01 / HOME &amp; REMINDERS</span>
            <h3>One-tap dose logging.</h3>
            <p>
              Keep daily, weekday, or custom-interval schedules in view with per-peptide reminders
              and fast dose details (amount, time, site, and note).
            </p>
          </article>

          <article>
            <div className="feature-badge">
              <Icon name="pin" size={24} />
            </div>
            <span className="step-number">02 / PROGRESS &amp; SITES</span>
            <h3>Calm history &amp; visual sites.</h3>
            <p>
              Review logged history, notes, optional Apple Health weight trends, and a read-only 3D
              body map of your previously recorded injection sites.
            </p>
          </article>

          <article>
            <div className="feature-badge">
              <Icon name="vault" size={24} />
            </div>
            <span className="step-number">03 / MANUAL VAULT</span>
            <h3>Supplies, strictly as entered.</h3>
            <p>
              Track vials (unmixed, mixed, used up) and bacteriostatic water bottles manually. Along
              never auto-deducts from vials or calculates concentration.
            </p>
          </article>
        </div>
      </section>

      <section className="scope-section">
        <span className="badge-circle">
          <Icon name="shield" size={22} />
        </span>
        <div>
          <h3>Clear non-medical boundaries.</h3>
          <p>
            Along is an adult record-keeping tool. It never recommends a peptide, dose amount,
            schedule, reconstitution volume, or cycle length, and makes no diagnostic or efficacy
            claims.
          </p>
        </div>
        <a href={`${routePath('home', BASE_URL)}?demo=1`}>
          Open full preview <Icon name="arrow" size={16} />
        </a>
      </section>

      <section className="waitlist-section" id="early-access">
        <div>
          <p className="eyebrow">IPHONE APP · COMING SOON</p>
          <h2>Private by default.<br />Simple membership.</h2>
          <p>
            Your Along data stays on your iPhone with optional encrypted-in-transit account backup and
            one-tap JSON export.
          </p>
          <span className="early-label">iOS 17+ · Native SwiftUI + Widgets</span>
          <div className="price-preview">
            <span>FREE TO START · ALONG PLUS</span>
            <strong>
              Yearly &amp; Monthly <small>via Apple App Store</small>
            </strong>
            <p>
              Free with one peptide. Along Plus is yearly (7-day free trial when offered) or monthly. Preview only — no checkout, billing,
              or payment is active on this website.
            </p>
          </div>
        </div>

        <WaitlistCard />
      </section>

      <div className="site-shell">
        <SiteFooter onNavigate={onNavigate} />
      </div>
    </>
  );
}

function WaitlistCard() {
  const config = useMemo(() => waitlistConfiguration(import.meta.env || {}), []);
  const [email, setEmail] = useState('');
  const [consent, setConsent] = useState(false);
  const [token, setToken] = useState('');
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const widgetHostRef = useRef(null);
  const widgetIdRef = useRef(null);

  useEffect(() => {
    if (!config.enabled) return undefined;
    let cancelled = false;
    const mountWidget = () => {
      if (cancelled || !widgetHostRef.current || !window.turnstile || widgetIdRef.current !== null) return;
      widgetIdRef.current = window.turnstile.render(widgetHostRef.current, {
        sitekey: config.key,
        action: 'waitlist',
        callback: value => setToken(value || ''),
        'expired-callback': () => setToken(''),
        'error-callback': () => setToken(''),
      });
    };
    if (window.turnstile) {
      mountWidget();
    } else {
      const existing = document.querySelector('script[data-along-turnstile="1"]');
      const script = existing || document.createElement('script');
      if (!existing) {
        script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
        script.async = true;
        script.defer = true;
        script.dataset.alongTurnstile = '1';
        document.head.appendChild(script);
      }
      script.addEventListener('load', mountWidget);
      return () => {
        cancelled = true;
        script.removeEventListener('load', mountWidget);
        if (window.turnstile && widgetIdRef.current !== null) {
          window.turnstile.remove(widgetIdRef.current);
          widgetIdRef.current = null;
        }
      };
    }
    return () => {
      cancelled = true;
      if (window.turnstile && widgetIdRef.current !== null) {
        window.turnstile.remove(widgetIdRef.current);
        widgetIdRef.current = null;
      }
    };
  }, [config.enabled, config.key]);

  const handleSubmit = async e => {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setError('');
    setStatus('');
    try {
      const message = await joinWaitlist({ config, email, consent, token });
      setStatus(message);
      setEmail('');
      setConsent(false);
      setToken('');
      if (window.turnstile && widgetIdRef.current !== null) {
        window.turnstile.reset(widgetIdRef.current);
      }
    } catch (err) {
      setError(err?.message || 'We could not save your interest. Please try again later.');
      if (window.turnstile && widgetIdRef.current !== null) {
        window.turnstile.reset(widgetIdRef.current);
        setToken('');
      }
    } finally {
      setBusy(false);
    }
  };

  if (!config.enabled) {
    return (
      <div className="waitlist-card">
        <span className="badge-circle waitlist-icon">
          <Icon name="clock" size={22} />
        </span>
        <h3>Launch updates opening soon.</h3>
        <p>
          A launch waitlist will open once App Store release prep is complete. Until then, you can
          explore the preview or review our legal policies.
        </p>
        <div className="preview-waitlist">
          <div className="email-placeholder" aria-hidden="true">
            Email signups are currently closed
          </div>
          <button type="button" className="button button-primary" disabled>
            Signups opening soon <Icon name="arrow" size={16} />
          </button>
          <p>Preview only. No email is collected and you have not joined a waitlist.</p>
        </div>
        <a href="#preview" className="text-button">
          Try the preview instead <Icon name="arrow" size={14} />
        </a>
      </div>
    );
  }

  return (
    <div className="waitlist-card">
      <span className="badge-circle waitlist-icon">
        <Icon name="clock" size={22} />
      </span>
      <h3>Get notified when Along launches.</h3>
      <p>
        One email when Along is available on the App Store. No spam, no payment taken.
      </p>
      <form className="preview-waitlist waitlist-form" onSubmit={handleSubmit} noValidate>
        <label className="sr-only" htmlFor="waitlist-email">Email address</label>
        <input
          id="waitlist-email"
          type="email"
          className="waitlist-input"
          autoComplete="email"
          placeholder="you@example.com"
          value={email}
          onChange={e => setEmail(e.target.value)}
          required
        />
        <label className="waitlist-consent">
          <input
            type="checkbox"
            checked={consent}
            onChange={e => setConsent(e.target.checked)}
          />
          <span>
            I agree to receive the Along launch email under the{' '}
            <a href={config.privacy} target="_blank" rel="noreferrer">Privacy Policy</a>.
          </span>
        </label>
        <div className="waitlist-turnstile" ref={widgetHostRef} />
        <button
          type="submit"
          className="button button-primary"
          disabled={busy || !email.trim() || !consent || !token}
        >
          {busy ? 'Sending…' : 'Join launch list'} <Icon name="arrow" size={16} />
        </button>
        {error ? <p className="waitlist-feedback waitlist-error" role="alert">{error}</p> : null}
        {status ? <p className="waitlist-feedback waitlist-success" role="status">{status}</p> : null}
      </form>
      <a href="#preview" className="text-button">
        Try the preview instead <Icon name="arrow" size={14} />
      </a>
    </div>
  );
}

function App() {
  const [route, setRoute] = useState(() =>
    resolveRoute(window.location.pathname, window.location.hash, BASE_URL)
  );

  useEffect(() => {
    const sync = () => setRoute(resolveRoute(window.location.pathname, window.location.hash, BASE_URL));
    window.addEventListener('popstate', sync);
    window.addEventListener('hashchange', sync);
    return () => {
      window.removeEventListener('popstate', sync);
      window.removeEventListener('hashchange', sync);
    };
  }, []);

  useEffect(() => {
    document.title = routeTitle(route);
  }, [route]);

  const navigate = nextRoute => {
    const nextPath = routePath(nextRoute, BASE_URL);
    if (window.location.pathname !== nextPath || window.location.hash) {
      window.history.pushState({}, '', nextPath);
    }
    setRoute(nextRoute);
    window.scrollTo({ top: 0, behavior: 'auto' });
  };

  if (demoOnly) {
    return (
      <div className="demo-stage">
        <a className="demo-back" href={routePath('home', BASE_URL)}>
          ← Back to Along
        </a>
        <DaybookPreview />
      </div>
    );
  }

  if (route !== 'home') {
    return <LegalPage route={route} onNavigate={navigate} />;
  }

  return <LandingPage onNavigate={navigate} />;
}

createRoot(document.getElementById('root')).render(<App />);
