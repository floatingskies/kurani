#!/bin/sh
# Kurani - pos-instalacao do Calamares
# Executado dentro do chroot do sistema instalado (shellprocess, dontChroot:
# false). Remove residuos do live, desliga o autologin e reativa os servicos
# com SysVinit (update-rc.d), sem systemctl.
set -e

export PATH=/usr/sbin:/usr/bin:/sbin:/bin

# --- Residuos do sistema live ---
rm -f /etc/sudoers.d/kurani-live
rm -f /etc/sddm.conf 2>/dev/null || true
rm -rf /etc/live
rm -f /etc/apt/sources.list.d/live.list 2>/dev/null || true

# --- SDDM: remove o autologin do live, mantem o tema Breeze ---
mkdir -p /etc/sddm.conf.d
cat > /etc/sddm.conf.d/10-kurani.conf <<'EOF'
[General]
Numlock=on
EOF
chmod 0644 /etc/sddm.conf.d/10-kurani.conf

# --- Teclado padrao Brasil (abnt2) se o usuario nao trocou ---
if [ -f /etc/default/keyboard ]; then
    sed -i 's/^XKBLAYOUT=.*/XKBLAYOUT="br"/' /etc/default/keyboard 2>/dev/null || true
    sed -i 's/^XKBVARIANT=.*/XKBVARIANT=""/' /etc/default/keyboard 2>/dev/null || true
    if command -v setupcon >/dev/null 2>&1; then
        setupcon --force >/dev/null 2>&1 || true
    fi
fi

# --- Servicos SysVinit do sistema instalado ---
for s in network-manager sddm zramswap kurani-bootcheck kurani-updates kurani-backup-setup cron elogind dbus; do
    if [ -x "/etc/init.d/$s" ]; then
        update-rc.d "$s" defaults >/dev/null 2>&1 || true
    fi
done
# O live-config e o live-boot nao existem mais no sistema instalado.
update-rc.d -f live-config remove >/dev/null 2>&1 || true
rm -f /etc/rc*.d/*live-config* /etc/rc*.d/*live-boot* 2>/dev/null || true
rm -f /etc/init.d/live-config /etc/init.d/live-boot 2>/dev/null || true

# O ifupdown nao e necessario (NetworkManager cuida da rede).
update-rc.d -f networking remove >/dev/null 2>&1 || true

# --- Marca de sistema instalado (esconde instalador na Area de Trabalho/Central) ---
mkdir -p /etc/kurani
date -Is > /etc/kurani/installed 2>/dev/null || echo "installed" > /etc/kurani/installed
# O Instalar Kurani some de vez no sistema instalado: menu, atalho do skel e
# atalhos das Areas de Trabalho (o kurani-desktop-sync abaixa tambem o menu
# com Hidden=true para cada usuario, inclusive se um upgrade restaurar o .desktop).
rm -f /usr/share/applications/kurani-install.desktop
rm -f /etc/skel/Desktop/kurani-install.desktop
for home in /home/*; do
    [ -d "$home" ] || continue
    rm -f "$home/Desktop/kurani-install.desktop" 2>/dev/null || true
    rm -f "$home/Área de Trabalho/kurani-install.desktop" 2>/dev/null || true
done

# --- Idioma padrao: portugues do Brasil (se o usuario nao escolheu outro) ---
if [ ! -s /etc/default/locale ] || ! grep -q '^LANG=' /etc/default/locale 2>/dev/null; then
    cat > /etc/default/locale <<'EOF'
LANG=pt_BR.UTF-8
LANGUAGE=pt_BR:en_US
LC_TIME=pt_BR.UTF-8
LC_NUMERIC=pt_BR.UTF-8
LC_MONETARY=pt_BR.UTF-8
LC_PAPER=pt_BR.UTF-8
LC_NAME=pt_BR.UTF-8
LC_ADDRESS=pt_BR.UTF-8
LC_TELEPHONE=pt_BR.UTF-8
LC_MEASUREMENT=pt_BR.UTF-8
EOF
    chmod 0644 /etc/default/locale
fi

# --- Pastas padrao XDG (Documentos, Downloads, Imagens...) e icones dinamicos ---
# O xdg-user-dirs-update cria as pastas em pt_BR como o usuario; o
# kurani-desktop-sync remove o atalho "Instalar Kurani" (sistema instalado)
# e esconde a entrada do instalador no menu de aplicativos.
for home in /home/*; do
    [ -d "$home" ] || continue
    u="$(basename "$home")"
    id "$u" >/dev/null 2>&1 || continue
    if command -v runuser >/dev/null 2>&1; then
        runuser -u "$u" -- env HOME="$home" LANG=pt_BR.UTF-8 LANGUAGE=pt_BR:en_US \
            xdg-user-dirs-update --force >/dev/null 2>&1 || true
        if [ -x /usr/local/bin/kurani-desktop-sync ]; then
            runuser -u "$u" -- env HOME="$home" /usr/local/bin/kurani-desktop-sync >/dev/null 2>&1 || true
        fi
    fi
done

# --- GRUB: nome Kurani + kernels instalados (atual do backports e LTS) ---
if [ -x /usr/sbin/update-grub ]; then
    /usr/sbin/update-grub >/dev/null 2>&1 || true
fi

exit 0
