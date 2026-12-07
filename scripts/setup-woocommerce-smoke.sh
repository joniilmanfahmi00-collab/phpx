#!/usr/bin/env bash
# P0-D: provision WooCommerce (real upstream plugin) on the scripted WordPress
# install. Unmodified app/plugin source; deployment config + catalog content
# only. Idempotent: skips when the plugin is active and the smoke product exists.
# Requires: provisioned WordPress (scripts/setup-wordpress-smoke.sh) + wp-cli.
set -euo pipefail
DIR="${PHPX_WORDPRESS_DIR:-data/smoke/wordpress}"
WP="${WP_CLI:-wp}"
export WP_CLI_SUPPRESS_GLOBAL_PARAMS=1

if [ ! -f "$DIR/wp-config.php" ]; then
  echo "[wc-smoke] no WordPress install at $DIR (run setup-wordpress-smoke.sh first)"; exit 2
fi
if ! command -v "$WP" >/dev/null && [ "$WP" = "wp" ]; then
  echo "wp-cli not found (set WP_CLI)"; exit 2
fi
if ! "$WP" plugin is-active woocommerce --path="$DIR" 2>/dev/null; then
  "$WP" plugin install woocommerce --activate --path="$DIR"
fi
# WooCommerce pages (Shop/Cart/Checkout) are created by the setup wizard, not
# by plugin activation. Without them /shop/ falls back to a not-found template
# (HTTP 200 via CLI-SAPI) and the shop loop test fails while product/REST pass.
# Best-effort: older/newer wp-cli+WC combos name the tool differently.
"$WP" wc tool run install_pages --user=admin --path="$DIR" >/dev/null 2>&1 || true
"$WP" rewrite flush --hard --path="$DIR" >/dev/null 2>&1 || true
# Fixed smoke product (stable slug for tests).
# Prefer the WC CLI so product_type + visibility terms are correct: a bare
# `wp post create --post_type=product` leaves the product resolvable via its
# permalink and REST while the shop loop hides it (exactly the observed
# 12-pass/1-fail signature). Fall back to the raw-post path on older stacks.
ID=$("$WP" wc product list --slug=smoke-pixel --fields=id --format=ids --path="$DIR" --user=admin 2>/dev/null | tr ' ' '\n' | head -1 || true)
if [ -z "${ID:-}" ]; then
  ID=$("$WP" wc product create --path="$DIR" --user=admin --name="Smoke Pixel" --slug=smoke-pixel --type=simple --status=publish --regular_price=25 --stock_status=instock --catalog_visibility=visible --porcelain 2>/dev/null || true)
fi
if [ -z "${ID:-}" ]; then
  if ! "$WP" post get 12 --path="$DIR" >/dev/null 2>&1; then
    "$WP" post create --path="$DIR" --post_type=product --post_title="Smoke Pixel" \
      --post_status=publish --porcelain >/dev/null
  fi
  ID=$("$WP" post list --path="$DIR" --post_type=product --fields=ID --format=ids | tr ' ' '\n' | head -1)
  "$WP" post term add "$ID" product_type simple --path="$DIR" >/dev/null 2>&1 || true
fi
"$WP" post meta set "$ID" _price 25 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _regular_price 25 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _stock_status instock --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _stock 100 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _visibility visible --path="$DIR" >/dev/null 2>&1 || true
# Catalog visibility taxonomy (newer WC hides products without it from the shop
# loop while product/REST still resolve). Best-effort across wp-cli versions.
"$WP" wc product update "$ID" --catalog_visibility=visible --status=publish --path="$DIR" >/dev/null 2>&1 || true
echo "[wc-smoke] ready at $DIR ($("$WP" plugin get woocommerce --field=version --path="$DIR" 2>/dev/null || echo version-unknown), product id=$ID)"
