FROM fedora:latest

# Install general development tools, OpenSSH, and systemd for the container machine.
# Remove any package-generated host keys in this same image layer.
RUN dnf update -y && dnf install -y \
      curl ca-certificates git sudo systemd openssh-server \
      gcc gcc-c++ make pkgconf-pkg-config gnupg2 vim unzip tzdata htop file procps-ng cracklib-dicts \
      nodejs \
 && rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub \
 && dnf clean all

# Passwordless sudo for all users
RUN echo 'ALL ALL=(ALL:ALL) NOPASSWD: ALL' > /etc/sudoers.d/nopasswd \
 && chmod 0440 /etc/sudoers.d/nopasswd

# Install Homebrew as an unprivileged user; the machine user can take ownership
# after the machine is created (its username is not known at image build time).
RUN useradd --create-home --shell /bin/bash homebrew \
 && curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o /tmp/homebrew-install.sh \
 && sudo -u homebrew NONINTERACTIVE=1 bash /tmp/homebrew-install.sh \
 && rm /tmp/homebrew-install.sh

ENV PATH="/home/linuxbrew/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/sbin:${PATH}"

# Fedora's sshd-keygen.target generates missing host keys when each guest starts.
# Configure OpenSSH for local-only use:
#   - Both password and public key auth enabled (no brute-force risk on loopback)
#   - UseDNS no             — skip reverse DNS lookup, avoids multi-second connect delay
#   - GSSAPIAuthentication no — skip GSSAPI negotiation, faster handshake
RUN mkdir -p /var/run/sshd \
 && sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/'                    /etc/ssh/sshd_config \
 && sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/'     /etc/ssh/sshd_config \
 && sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/'         /etc/ssh/sshd_config \
 && echo 'UseDNS no'               >> /etc/ssh/sshd_config \
 && echo 'GSSAPIAuthentication no' >> /etc/ssh/sshd_config \
 && systemctl enable sshd

RUN systemctl mask getty@.service systemd-logind.service || true

# Fail the build if a later step introduces a host key into the image.
RUN for key in /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub; do \
      if [ -e "$key" ] || [ -L "$key" ]; then \
        echo "Unexpected SSH host key in image: $key" >&2; exit 1; \
      fi; \
    done

EXPOSE 22
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
