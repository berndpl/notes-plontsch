// Tap or click a captioned picture in a post to see it larger.
// Uses the native <dialog>: it brings Escape, focus handling and the backdrop, so no library is needed.
// Only captioned pictures (followed by .post-photo-caption) take part, so decorative images stay as they are.
(() => {
  const pictures = [...document.querySelectorAll('article > p > img')].filter(
    (img) => !img.closest('a') && img.parentElement.nextElementSibling?.classList.contains('post-photo-caption')
  );
  if (!pictures.length || !window.HTMLDialogElement) return;

  const dialog = document.createElement('dialog');
  dialog.className = 'lightbox';
  dialog.setAttribute('aria-label', 'Larger picture');
  dialog.innerHTML =
    '<button class="lightbox-close" type="button" aria-label="Close">×</button><div class="lightbox-scroll"><img alt=""></div>';
  document.body.append(dialog);
  const scroller = dialog.querySelector('.lightbox-scroll');
  const large = scroller.querySelector('img');

  const open = (img) => {
    large.src = img.currentSrc || img.src;
    large.alt = img.alt;
    // Never larger than the file itself, so it stays sharp.
    large.style.setProperty('--natural-width', `${img.naturalWidth}px`);
    large.style.setProperty('--ratio', img.naturalWidth / img.naturalHeight);
    dialog.showModal();
    scroller.scrollTo(0, 0);
  };

  for (const img of pictures) {
    img.classList.add('is-zoomable');
    img.tabIndex = 0;
    img.setAttribute('role', 'button');
    img.setAttribute('aria-label', `View larger: ${img.alt}`);
    img.addEventListener('click', () => open(img));
    img.addEventListener('keydown', (event) => {
      if (event.key !== 'Enter' && event.key !== ' ') return;
      event.preventDefault();
      open(img);
    });
  }

  // A tap anywhere closes. Dragging to look around does not fire a click.
  dialog.addEventListener('click', () => dialog.close());
})();
