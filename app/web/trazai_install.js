(() => {
  let install = null;
  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault();
    install = event;
  });
  window.addEventListener('appinstalled', () => { install = null; });
  window.trazaiInstall = async () => {
    if (!install) return false;
    const prompt = install;
    install = null;
    await prompt.prompt();
    return (await prompt.userChoice).outcome === 'accepted';
  };
  window.trazaiFullscreen = async () => {
    if (document.fullscreenElement) await document.exitFullscreen();
    else await document.documentElement.requestFullscreen();
  };
})();
