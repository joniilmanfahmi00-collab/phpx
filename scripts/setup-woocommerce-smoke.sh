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
# The smoke fixture is a PUBLIC catalog: coming-soon mode must be off
# regardless of WC defaults. WC enables it for new stores; guests then get
# the woocommerce/coming-soon block instead of the product loop, while the
# product permalink + authenticated REST still resolve (the exact 12-pass/
# 1-fail signature: len=79938, no "Add to cart", no "No products").
"$WP" option update woocommerce_coming_soon no --path="$DIR" 2>&1 || true
# Fixed smoke product (stable slug for tests).
# Prefer the WC CLI so product_type + visibility terms are correct: a bare
# `wp post create --post_type=product` leaves the product resolvable via its
# permalink and REST while the shop loop hides it (exactly the observed
# 12-pass/1-fail signature). Fall back to the raw-post path on older stacks.
# WC command output is echoed (not suppressed) so the next CI red shows which
# branch ran; numeric IDs are filtered so warnings never become the ID.
WC_LIST_OUT=$("$WP" wc product list --slug=smoke-pixel --fields=id --format=ids --path="$DIR" --user=admin 2>&1 || true)
echo "[wc-smoke] wc list: $WC_LIST_OUT"
ID=$(echo "$WC_LIST_OUT" | tr ' ' '\n' | grep -E '^[0-9]+$' | head -1 || true)
if [ -z "${ID:-}" ]; then
  WC_CREATE_OUT=$("$WP" wc product create --path="$DIR" --user=admin --name="Smoke Pixel" --slug=smoke-pixel --type=simple --status=publish --regular_price=25 --catalog_visibility=visible --porcelain 2>&1 || true)
  echo "[wc-smoke] wc create: $WC_CREATE_OUT"
  ID=$(echo "$WC_CREATE_OUT" | grep -E '^[0-9]+$' | head -1 || true)
fi
if [ -z "${ID:-}" ]; then
  echo "[wc-smoke] WC CLI unavailable, using raw-post fallback"
  if ! "$WP" post get 12 --path="$DIR" >/dev/null 2>&1; then
    "$WP" post create --path="$DIR" --post_type=product --post_title="Smoke Pixel" \
      --post_status=publish --porcelain >/dev/null
  fi
  ID=$("$WP" post list --path="$DIR" --post_type=product --fields=ID --format=ids | tr ' ' '\n' | head -1)
  "$WP" post term add "$ID" product_type simple --path="$DIR" >/dev/null 2>&1 || true
fi
echo "[wc-smoke] product id=$ID detail:"
"$WP" wc product get "$ID" --fields=id,slug,status,type,catalog_visibility,price --path="$DIR" --user=admin 2>&1 || true
"$WP" post meta set "$ID" _price 25 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _regular_price 25 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _stock_status instock --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _stock 100 --path="$DIR" >/dev/null
"$WP" post meta set "$ID" _visibility visible --path="$DIR" >/dev/null 2>&1 || true
# Catalog visibility taxonomy (newer WC hides products without it from the shop
# loop while product/REST still resolve). Echoed so CI shows success/failure.
"$WP" wc product update "$ID" --catalog_visibility=visible --status=publish --path="$DIR" --user=admin 2>&1 || true
WC_VER=$("$WP" plugin get woocommerce --field=version --path="$DIR" 2>&1 || true)
echo "[wc-smoke] ready at $DIR (wc-version='${WC_VER:-unknown}', product id=$ID)"
# --- Shop-loop diagnostics (CI forensics for woocommerce_shop_lists_product) ---
# Server-side state the shop loop depends on, dumped verbatim so a red run
# shows whether the product, its terms, its lookup row, the shop page, the
# active theme, or store visibility is the odd one out.
echo "[wc-smoke] theme: $("$WP" theme list --status=active --fields=name,version --format=csv --path="$DIR" 2>&1 || true)"
for opt in woocommerce_shop_page_id woocommerce_coming_soon woocommerce_hide_out_of_stock_items template stylesheet; do
  echo "[wc-smoke] option $opt=$("$WP" option get "$opt" --path="$DIR" 2>&1 || true)"
done
echo "[wc-smoke] terms product_type: $("$WP" post term list "$ID" product_type --fields=slug --format=csv --path="$DIR" 2>&1 || true)"
echo "[wc-smoke] terms product_visibility: $("$WP" post term list "$ID" product_visibility --fields=slug --format=csv --path="$DIR" 2>&1 || true)"
"$WP" eval "global \$wpdb; \$p = wc_get_product($ID); echo '[wc-smoke] wc_get_product: ' . json_encode(\$p ? array(\$p->get_type(), \$p->get_status(), \$p->get_catalog_visibility(), \$p->get_stock_status(), \$p->is_visible(), \$p->is_purchasable(), \$p->get_price()) : null) . PHP_EOL; \$r = \$wpdb->get_results(\"SELECT product_id, stock_status, min_price, max_price FROM {\$wpdb->prefix}wc_product_meta_lookup WHERE product_id = $ID\"); echo '[wc-smoke] lookup: ' . json_encode(\$r) . PHP_EOL; echo '[wc-smoke] wc tables: ' . implode(',', array_filter(\$wpdb->get_col(\"SHOW TABLES\"), function(\$t){ return strpos(\$t, 'wc_') !== false || strpos(\$t, 'woocommerce') !== false; })) . PHP_EOL;" --path="$DIR" 2>&1 || true
