(function () {
  const REPO = 'Nicolas11Leon/Tunner';
  const BASE_DL = `https://github.com/${REPO}/releases/latest/download`;

  function detectTarget() {
    const ua = navigator.userAgent.toLowerCase();
    const platform = (navigator.platform || '').toLowerCase();
    const isArm = ua.includes('arm') || ua.includes('aarch64') || platform.includes('arm');

    if (ua.includes('android')) {
      return { label: 'Android APK Universal', asset: 'Tunner-android-universal.apk' };
    }
    if (ua.includes('mac') || platform.includes('mac')) {
      return isArm
        ? { label: 'macOS Apple Silicon (ARM64)', asset: 'Tunner-macos-arm64.zip' }
        : { label: 'macOS (Apple Silicon / Intel)', asset: 'Tunner-macos-arm64.zip' };
    }
    if (ua.includes('win') || platform.includes('win')) {
      return isArm
        ? { label: 'Windows ARM64', asset: 'Tunner-windows-arm64.zip' }
        : { label: 'Windows 64-bit (x64)', asset: 'Tunner-windows-x64.zip' };
    }
    if (ua.includes('linux') || platform.includes('linux')) {
      return isArm
        ? { label: 'Linux ARM64', asset: 'Tunner-linux-arm64.tar.gz' }
        : { label: 'Linux 64-bit (x64)', asset: 'Tunner-linux-x64.tar.gz' };
    }
    return { label: 'GitHub Releases', asset: null };
  }

  const target = detectTarget();
  const primaryBtn = document.getElementById('primary-download');
  const detectedText = document.getElementById('detected-os-text');

  if (target.asset && primaryBtn) {
    primaryBtn.textContent = `Descargar para ${target.label}`;
    primaryBtn.href = `${BASE_DL}/${target.asset}`;
  }
  if (detectedText) {
    detectedText.textContent = `Sistema detectado: ${target.label}`;
  }

  fetch(`https://api.github.com/repos/${REPO}/releases/latest`)
    .then((r) => (r.ok ? r.json() : null))
    .then((release) => {
      if (!release || !release.tag_name) return;
      const badge = document.getElementById('version-badge');
      const meta = document.getElementById('release-meta');
      if (badge) badge.textContent = release.tag_name;
      if (meta) {
        const date = new Date(release.published_at).toLocaleDateString('es-ES');
        meta.textContent = `Última versión oficial: ${release.tag_name} · Publicada el ${date}`;
      }
      const assetMap = new Map((release.assets || []).map((a) => [a.name, a]));
      document.querySelectorAll('[data-asset]').forEach((el) => {
        const name = el.getAttribute('data-asset');
        const info = assetMap.get(name);
        if (info) {
          el.href = info.browser_download_url;
          const mb = (info.size / (1024 * 1024)).toFixed(1);
          const small = el.querySelector('small');
          if (small && info.size > 10000) small.textContent = `${mb} MB`;
        }
      });
    })
    .catch(() => {});
})();
