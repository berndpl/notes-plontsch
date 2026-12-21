(() => {
  const strikes = document.querySelectorAll('.about-page del');
  if (!strikes.length) return;

  // An SVG loaded as a background image cannot resolve the page's CSS variables.
  const ink = document.createElement('span');
  ink.hidden = true;
  ink.style.color = 'var(--theme-link)';
  ink.style.forcedColorAdjust = 'none';
  document.body.append(ink);

  function updateStroke() {
    const color = getComputedStyle(ink).color;
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 8" preserveAspectRatio="none"><path d="M1 4.8C12 5.6 21 1 34 2.6S48 6.5 61 4.2 75 1.1 87 2.9 104 6.2 119 3.6" fill="none" stroke="${color}" stroke-width="1.6" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>`;
    const image = `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;
    strikes.forEach((strike) => {
      strike.style.setProperty('--about-pen-image', image);
      strike.setAttribute('data-pen-stroke', '');
    });
  }

  updateStroke();
  window.addEventListener('family-accent-change', updateStroke);
})();
