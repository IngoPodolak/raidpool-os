#!/bin/sh
set -e
systemctl enable raidpool-setup.service raidpool-kiosk.service NetworkManager.service avahi-daemon.service systemd-resolved.service
systemctl disable getty@tty1.service || true
systemctl set-default multi-user.target
# Während des Setups weder Standby noch dunkler Bildschirm
mkdir -p /etc/systemd/logind.conf.d
printf '[Login]\nHandleLidSwitch=ignore\nIdleAction=ignore\n' > /etc/systemd/logind.conf.d/raidpool.conf
systemctl mask sleep.target suspend.target hibernate.target
passwd -l root
