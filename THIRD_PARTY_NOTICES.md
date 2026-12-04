# Third-Party Notices

The prebuilt release archive (`sufe-vpn-macos-arm64.tar.gz`) bundles the following open-source components:

1. **OpenConnect (`openconnect` v9.21, patched)**
   - Upstream: https://www.infradead.org/openconnect/
   - License: **LGPL-2.1-only**
   - Modifications: `patches/openconnect-9.21-array-large-json.patch` (included in this repository under the same license)

2. **vpnc-scripts (`vpnc-script`)**
   - Upstream: https://gitlab.com/openconnect/vpnc-scripts
   - License: **GPL-2.0-or-later**

3. **Bundled Runtime Libraries**
   - GnuTLS (`libgnutls`), Nettle (`libnettle`, `libhogweed`), GMP (`libgmp`), p11-kit (`libp11-kit`), libtasn1 (`libtasn1`), libidn2 (`libidn2`), libunistring (`libunistring`), gettext (`libintl`), and transitive dependencies from Homebrew.
   - Each library remains under its respective upstream open-source license (LGPL-2.1+ / GPL-3.0+ / MIT / BSD).
