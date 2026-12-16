-- 007: random serial numbers (SKUs) for products and variants,
-- and roll variant opening stock up into the parent product's stock.

-- Random, unique SKU: PREFIX-XXXXXX (no easily-confused characters).
-- Unique across both products and variants in the workspace.
create or replace function generate_sku(p_workspace_id uuid) returns text as $$
declare
  v_prefix text;
  v_chars  constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_sku    text;
  i        integer;
begin
  select coalesce(nullif(trim(sku_prefix), ''), 'SKU') into v_prefix
    from workspace_settings where workspace_id = p_workspace_id;
  v_prefix := coalesce(v_prefix, 'SKU');
  loop
    v_sku := v_prefix || '-';
    for i in 1..6 loop
      v_sku := v_sku || substr(v_chars, 1 + floor(random() * length(v_chars))::int, 1);
    end loop;
    exit when not exists (select 1 from products where workspace_id = p_workspace_id and sku = v_sku)
          and not exists (select 1 from product_variants where workspace_id = p_workspace_id and sku = v_sku);
  end loop;
  return v_sku;
end;
$$ language plpgsql;

create or replace function create_product(
  p_workspace_id  uuid,
  p_sku           text,
  p_name          text,
  p_brand         text,
  p_category_id   uuid,
  p_supplier_id   uuid,
  p_description   text,
  p_barcode       text,
  p_image_url     text,
  p_selling_price bigint,
  p_purchase_price bigint,
  p_stock_qty     integer,
  p_min_stock     integer,
  p_attributes    jsonb,
  p_variants      jsonb
) returns uuid as $$
declare
  v_product_id uuid;
  v_attr jsonb;
  v_variant jsonb;
  v_variant_id uuid;
  v_vsku text;
  v_qty integer;
  v_has_variants boolean := p_variants is not null and jsonb_array_length(p_variants) > 0;
  v_variant_total integer := 0;
begin
  insert into products (
    workspace_id, sku, name, brand, category_id, supplier_id,
    description, barcode, image_url, selling_price, purchase_price,
    stock_qty, min_stock, has_variants, created_by
  ) values (
    p_workspace_id, trim(p_sku), trim(p_name), nullif(trim(p_brand), ''),
    p_category_id, p_supplier_id,
    nullif(trim(p_description), ''), nullif(trim(p_barcode), ''),
    p_image_url, p_selling_price, p_purchase_price,
    0, p_min_stock, v_has_variants, app_user_id()
  ) returning id into v_product_id;

  if not v_has_variants and p_stock_qty > 0 then
    perform apply_stock_change(
      p_workspace_id, v_product_id, null,
      'opening_stock', p_stock_qty, 'product', v_product_id,
      'opening', null, false
    );
  end if;

  if p_attributes is not null then
    for v_attr in select * from jsonb_array_elements(p_attributes) loop
      insert into product_attribute_values (workspace_id, product_id, attribute_id, value)
      values (p_workspace_id, v_product_id, (v_attr->>'attribute_id')::uuid, v_attr->'value');
    end loop;
  end if;

  if v_has_variants then
    for v_variant in select * from jsonb_array_elements(p_variants) loop
      v_vsku := nullif(trim(v_variant->>'sku'), '');
      if v_vsku is null then
        v_vsku := generate_sku(p_workspace_id);
      end if;
      v_qty := greatest(coalesce(nullif(v_variant->>'stock_qty','')::integer, 0), 0);

      insert into product_variants (
        workspace_id, product_id, sku, name, attributes, barcode,
        price_override, stock_qty, min_stock
      ) values (
        p_workspace_id, v_product_id, v_vsku, trim(v_variant->>'name'),
        coalesce(v_variant->'attributes', '{}'::jsonb), nullif(trim(v_variant->>'barcode'), ''),
        nullif(v_variant->>'price_override','')::bigint,
        0,
        coalesce(nullif(v_variant->>'min_stock','')::integer, 0)
      ) returning id into v_variant_id;

      if v_qty > 0 then
        perform apply_stock_change(
          p_workspace_id, v_product_id, v_variant_id,
          'opening_stock', v_qty, 'product', v_product_id, 'opening', null, false
        );
      end if;
      v_variant_total := v_variant_total + v_qty;
    end loop;

    -- show the combined variant stock on the product itself
    update products set stock_qty = v_variant_total where id = v_product_id;
  end if;

  return v_product_id;
end;
$$ language plpgsql;
