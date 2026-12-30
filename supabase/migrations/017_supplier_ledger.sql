-- Requires staff PIN verification and dashboard rules (016).
-- Supports multi-category suppliers (groups jsonb array) with backward compatibility for legacy group text.
begin;

create table if not exists public.supplier_events (
  seq bigint generated always as identity primary key,
  event_id uuid unique not null,
  recorded_at timestamptz not null default now(),
  payload jsonb not null
);

alter table public.supplier_events enable row level security;
revoke all on public.supplier_events from public, anon, authenticated;

-- Latest version of each financial entry, retaining the original ID for links.
create or replace view public.supplier_current_entries as
select distinct on (logical_id) logical_id,
  payload || jsonb_build_object('id',logical_id,'kind',replace(payload->>'kind','edit_','')) as payload
from (
  select seq,payload,case when payload->>'kind' in ('edit_bill','edit_payment')
    then payload->>'target' else payload->>'id' end as logical_id
  from public.supplier_events
  where payload->>'kind' in ('bill','payment','edit_bill','edit_payment')
) versions
order by logical_id,seq desc;
revoke all on public.supplier_current_entries from public,anon,authenticated;

create or replace function public.supplier_ledger(
  p_staff text,
  p_pin text,
  p_revision bigint,
  p_entry jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  auth_result jsonb;
  staff_role text;
  modules jsonb;
  k text := p_entry->>'kind';
  ref text := case when k = 'void' then p_entry->>'target' else p_entry->>'bill' end;
  parent jsonb;
  prior jsonb;
  edit_target text;
  paid bigint;
  outstanding record;
  target_found boolean;
  split_valid boolean;
  remaining bigint;
  portion bigint;
  allocations jsonb := '[]'::jsonb;
  initial_payment jsonb;
  history jsonb;
  category_names text[] := array['Milk / Dairy','Dal','Besan','Grocery','Cold drinks','Biscuits','Gajak'];
  assignments jsonb := '{}'::jsonb;
  vendor_meta jsonb := '{}'::jsonb;
  item jsonb;
  old_name text := p_entry->>'old';
  new_name text := nullif(trim(coalesce(p_entry->>'name', '')), '');
  v_groups jsonb;
  v_group_elem text;
  v_seen text[];
  v_updated jsonb;
  v_key text;
  v_val jsonb;
  v_phone text;
  product_rows jsonb;
  line_total numeric;
  invoice_total numeric := 0;
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
  v_bill_date date;
  v_due_date date;
  v_has_exclusive boolean := false;
begin
  auth_result := public.verify_staff_pin('supplier_accounts', p_pin);
  if (auth_result->>'success') is distinct from 'true'
     or p_staff is null
     or coalesce(auth_result#>>'{staff,staff_code}', auth_result#>>'{staff,id}') is distinct from p_staff
     or not exists (
       select from public.staff_profiles
       where id::text = auth_result#>>'{staff,id}' and has_terminal_access
     ) then
    return jsonb_build_object('error', 'Check your staff PIN and terminal access, or retry after lockout.');
  end if;

  staff_role := lower(auth_result#>>'{staff,role}');
  select role_permissions->staff_role->'modules'
    into modules
    from public.restaurant_settings
    order by updated_at desc
    limit 1;

  if not coalesce(staff_role = 'owner' or coalesce(modules ? 'suppliers', staff_role = 'manager'), false) then
    return jsonb_build_object('error', 'Supplier access is disabled for this role.');
  end if;

  if p_entry is not null then
    if k='bill_with_payment' then
      initial_payment := p_entry->'initialPayment';
      if jsonb_typeof(initial_payment) is distinct from 'object'
         or jsonb_typeof(initial_payment->'id') is distinct from 'string'
         or (initial_payment->>'id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
         or jsonb_typeof(initial_payment->'amount') is distinct from 'number'
         or (initial_payment->>'amount') !~ '^[1-9][0-9]{0,10}$'
         or coalesce(initial_payment->>'method','') not in ('Cash','UPI','Bank transfer','Cheque') then
        return jsonb_build_object('error','Invalid initial payment.');
      end if;
      k := 'bill';
      p_entry := p_entry || jsonb_build_object('kind',k);
    elsif p_entry ? 'initialPayment' then
      return jsonb_build_object('error','Invalid payment request.');
    end if;

    -- Serialize postings, including reversals, before checking balances and categories.
    lock table public.supplier_events in share row exclusive mode;

    if jsonb_typeof(p_entry->'id') is distinct from 'string'
       or (p_entry->>'id') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      return jsonb_build_object('error', 'Invalid entry ID.');
    end if;

    if exists (select from public.supplier_events where event_id = (p_entry->>'id')::uuid) then
      if not exists (
        select from public.supplier_events
        where event_id = (p_entry->>'id')::uuid
          and payload = p_entry || jsonb_build_object('staff', p_staff)
      ) then
        return jsonb_build_object('error', 'Entry ID conflict. Refresh and try again.');
      end if;
    else
      if p_revision is distinct from (select count(*) from public.supplier_events) then
        return jsonb_build_object('error', 'Accounts changed. Refresh and try again.');
      end if;

      if k in ('edit_bill','edit_payment') then
        edit_target := p_entry->>'target';
        k := substr(k,6);
        select payload into prior from public.supplier_current_entries where logical_id=edit_target;
        if prior is null or prior->>'kind'<>k or jsonb_typeof(p_entry->'target') is distinct from 'string'
           or exists(select from public.supplier_events where payload->>'kind'='void' and payload->>'target'=edit_target)
           or (k='bill' and prior->'vendor' is distinct from p_entry->'vendor')
           or (k='payment' and prior->'bill' is distinct from p_entry->'bill') then
          return jsonb_build_object('error','Entry unavailable or linked account changed.');
        end if;
      end if;

      if k is null
         or k not in ('rename','delete','category','vendor','bill','payment','account_payment','edit_account_payment','delete_account_payment','void')
         or length(p_entry::text) > 40000
         or jsonb_typeof(p_entry->'note') is distinct from 'string'
         or (k in ('vendor','bill','category','rename')
             and (jsonb_typeof(p_entry->'name') is distinct from 'string' or trim(p_entry->>'name') = '')) then
        return jsonb_build_object('error', 'Invalid entry details.');
      end if;

      -- Older bills with only a total and suppliers without a catalogue remain valid.
      if (k='bill' and p_entry ? 'items') or (k='vendor' and p_entry ? 'products') then
        product_rows := case when k='bill' then p_entry->'items' else p_entry->'products' end;
        if jsonb_typeof(product_rows) is distinct from 'array' then
          return jsonb_build_object('error','Invalid product list.');
        end if;
        if jsonb_array_length(product_rows)>100 or (k='bill' and jsonb_array_length(product_rows)=0) then
          return jsonb_build_object('error','Use up to 100 products.');
        end if;
        for item in select jsonb_array_elements(product_rows) loop
          if jsonb_typeof(item->'name') is distinct from 'string'
             or length(trim(item->>'name')) not between 1 and 80
             or jsonb_typeof(item->'unit') is distinct from 'string'
             or length(trim(item->>'unit')) not between 1 and 80
             or jsonb_typeof(item->'rate') is distinct from 'number'
             or (item->>'rate') !~ '^[0-9]{1,11}$' then
            return jsonb_build_object('error','Check product name, unit and rate.');
          end if;
          if k='bill' then
            if jsonb_typeof(item->'quantity') is distinct from 'string'
               or (item->>'quantity') !~ '^[0-9]{1,7}([.][0-9]{1,3})?$'
               or jsonb_typeof(item->'amount') is distinct from 'number'
               or (item->>'amount') !~ '^[1-9][0-9]{0,10}$' then
              return jsonb_build_object('error','Invalid quantity or item amount.');
            end if;
            line_total := round((item->>'quantity')::numeric * (item->>'rate')::numeric);
            if line_total <> (item->>'amount')::numeric then
              return jsonb_build_object('error','Item amount does not match quantity and rate.');
            end if;
            invoice_total := invoice_total + line_total;
          end if;
        end loop;
        if k='bill' and invoice_total::text is distinct from p_entry->>'amount' then
          return jsonb_build_object('error','Bill total does not match items.');
        end if;
      end if;

      -- Replay the current categories, multi-category vendor assignments, and contact metadata under the posting lock.
      if k in ('category','rename','delete','vendor') then
        for item in
          select payload from public.supplier_events
          where payload->>'kind' in ('category','rename','delete','vendor')
          order by seq
        loop
          case item->>'kind'
            when 'category' then
              if not (trim(item->>'name') = any(category_names)) then
                category_names := array_append(category_names, trim(item->>'name'));
              end if;
            when 'vendor' then
              if jsonb_typeof(item->'groups') = 'array' and jsonb_array_length(item->'groups') > 0 then
                v_groups := item->'groups';
              elsif jsonb_typeof(item->'group') = 'string' and trim(item->>'group') <> '' then
                v_groups := jsonb_build_array(trim(item->>'group'));
              else
                v_groups := '[]'::jsonb;
              end if;
              assignments := assignments || jsonb_build_object(item->>'vendor', v_groups);
              vendor_meta := vendor_meta || jsonb_build_object(
                item->>'vendor',
                jsonb_build_object(
                  'name', lower(trim(coalesce(item->>'name', ''))),
                  'phone', regexp_replace(coalesce(item->>'phone', ''), '[\s()-]', '', 'g')
                )
              );
            else
              -- rename or delete
              category_names := array_remove(category_names, item->>'old');
              if item->>'kind' = 'rename' then
                category_names := array_append(category_names, trim(item->>'name'));
              end if;
              for v_key, v_val in select key, value from jsonb_each(assignments) loop
                v_updated := '[]'::jsonb;
                v_seen := array[]::text[];
                for v_group_elem in select jsonb_array_elements_text(v_val) loop
                  if v_group_elem = item->>'old' then
                    if item->>'kind' = 'rename' then
                      v_group_elem := trim(item->>'name');
                    else
                      v_group_elem := null;
                    end if;
                  end if;
                  if v_group_elem is not null and not (lower(v_group_elem) = any(v_seen)) then
                    v_seen := array_append(v_seen, lower(v_group_elem));
                    v_updated := v_updated || to_jsonb(v_group_elem);
                  end if;
                end loop;
                if item->>'kind' = 'delete'
                   and jsonb_array_length(v_updated) = 0
                   and nullif(trim(coalesce(item->>'name', '')), '') is not null then
                  v_updated := jsonb_build_array(trim(item->>'name'));
                end if;
                assignments := assignments || jsonb_build_object(v_key, v_updated);
              end loop;
          end case;
        end loop;

        if k in ('rename','delete') and (jsonb_typeof(p_entry->'old') is distinct from 'string' or not (old_name = any(category_names))) then
          return jsonb_build_object('error', 'Category no longer exists.');
        end if;

        if k in ('category','rename') and exists (
          select from unnest(category_names) n
          where lower(trim(n)) = lower(new_name) and (k = 'category' or n <> old_name)
        ) then
          return jsonb_build_object('error', 'Category already exists.');
        end if;

        if k = 'delete' then
          select exists (
            select from jsonb_each(assignments)
            where value = jsonb_build_array(old_name)
          ) into v_has_exclusive;

          if v_has_exclusive then
            if new_name is null or new_name = old_name or not (new_name = any(category_names)) then
              return jsonb_build_object('error', 'Choose a different category for suppliers that only use this one.');
            end if;
          elsif new_name is not null and (new_name = old_name or not (new_name = any(category_names))) then
            return jsonb_build_object('error', 'Choose a valid destination category.');
          end if;
        end if;
      end if;

      if k = 'vendor' then
        v_phone := regexp_replace(coalesce(p_entry->>'phone', ''), '[\s()-]', '', 'g');
        if jsonb_typeof(p_entry->'phone') is distinct from 'string'
           or v_phone !~ '^[+]?[0-9]{7,15}$'
           or jsonb_typeof(p_entry->'vendor') is distinct from 'string'
           or trim(p_entry->>'vendor') = '' then
          return jsonb_build_object('error', 'Enter 7–15 digits, optionally starting with +.');
        end if;

        if jsonb_typeof(p_entry->'groups') = 'array' then
          v_groups := p_entry->'groups';
        elsif jsonb_typeof(p_entry->'group') = 'string' and trim(p_entry->>'group') <> '' then
          v_groups := jsonb_build_array(trim(p_entry->>'group'));
        else
          v_groups := '[]'::jsonb;
        end if;

        if jsonb_array_length(v_groups) = 0 then
          return jsonb_build_object('error', 'Select at least one category.');
        end if;

        v_seen := array[]::text[];
        for v_val in select jsonb_array_elements(v_groups) loop
          if jsonb_typeof(v_val) is distinct from 'string' then
            return jsonb_build_object('error', 'Invalid category selection.');
          end if;
          v_group_elem := trim(v_val #>> '{}');
          if not (v_group_elem = any(category_names)) then
            return jsonb_build_object('error', format('Category "%s" no longer exists. Refresh and try again.', v_group_elem));
          end if;
          if lower(v_group_elem) = any(v_seen) then
            return jsonb_build_object('error', 'Duplicate category selected.');
          end if;
          v_seen := array_append(v_seen, lower(v_group_elem));
        end loop;

        if exists (
          select from jsonb_each(vendor_meta)
          where key <> p_entry->>'vendor'
            and value->>'name' = lower(new_name)
            and value->>'phone' = v_phone
        ) then
          return jsonb_build_object('error', 'Supplier already exists with the same name and phone.');
        end if;
      end if;

      if k in ('bill','payment','account_payment','edit_account_payment') then
        if jsonb_typeof(p_entry->'amount') is distinct from 'number'
           or (p_entry->>'amount') !~ '^[1-9][0-9]{0,10}$' then
          return jsonb_build_object('error', 'Enter a positive amount with up to two decimal places.');
        end if;
        if jsonb_typeof(p_entry->'date') is distinct from 'string'
           or (p_entry->>'date') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
          return jsonb_build_object('error', 'Choose a valid date.');
        end if;
        v_bill_date := (p_entry->>'date')::date;
        if v_bill_date > v_today then
          return jsonb_build_object('error', 'Date cannot be in the future.');
        end if;
      end if;

      if k in ('edit_account_payment','delete_account_payment') then
        if jsonb_typeof(p_entry->'target') is distinct from 'string'
           or jsonb_typeof(p_entry->'vendor') is distinct from 'string'
           or (k='edit_account_payment' and coalesce(p_entry->>'method','') not in ('Cash','UPI','Bank transfer','Cheque'))
           or (k='delete_account_payment' and trim(p_entry->>'note')='') then
          return jsonb_build_object('error','Invalid direct payment correction.');
        end if;

        -- Match cumulative payment ranges to cumulative bill ranges. Only active
        -- account shares are replaced. Bill-specific payments reserve capacity.
        with live as (
          select c.logical_id as uid,c.payload as data,o.seq,o.payload->>'accountPayment' as receipt
          from public.supplier_current_entries c
          join public.supplier_events o on o.payload->>'id'=c.logical_id
          where not exists(select from public.supplier_events v where v.payload->>'kind'='void' and v.payload->>'target'=c.logical_id)
        ), invoices as (
          select * from live where data->>'kind'='bill' and data->'vendor'=p_entry->'vendor'
        ), shares as (
          select p.* from live p join invoices b on b.uid=p.data->>'bill' where p.data->>'kind'='payment'
        ), capacity as (
          select b.uid,b.seq,b.data->>'date' as d,(b.data->>'amount')::bigint -
            coalesce((select sum((s.data->>'amount')::bigint) from shares s where s.receipt is null and s.data->>'bill'=b.uid),0) as amt
          from invoices b
        ), purchases as (
          select *,sum(amt) over(order by d,seq) as finish from capacity where amt>0
        ), totals as (
          select receipt as uid,sum((data->>'amount')::bigint) as amt from shares where receipt is not null group by receipt
        ), receipts as (
          select t.uid,o.seq,
            case when t.uid=p_entry->>'target' then p_entry else coalesce(last_edit.payload,o.payload) end as data,
            case when t.uid=p_entry->>'target' then (p_entry->>'amount')::bigint else t.amt end as amt
          from totals t join public.supplier_events o on o.payload->>'id'=t.uid
          left join lateral (select payload from public.supplier_events where payload->>'kind'='edit_account_payment'
            and payload->>'target'=t.uid order by seq desc limit 1) last_edit on true
          where o.payload->>'kind'='account_payment' and o.payload->'vendor'=p_entry->'vendor'
            and not (k='delete_account_payment' and t.uid=p_entry->>'target')
        ), funds as (
          select *,sum(amt) over(order by data->>'date',seq) as finish from receipts
        ), split as (
          select f.uid,f.data,f.seq,b.uid as bill_id,b.finish as bill_end,
            least(b.finish,f.finish)-greatest(b.finish-b.amt,f.finish-f.amt) as amt
          from purchases b join funds f on b.finish>f.finish-f.amt and f.finish>b.finish-b.amt
            and b.d<=f.data->>'date'
        )
        select exists(select from totals where uid=p_entry->>'target'),
          (select count(*) from receipts)=(select count(*) from totals)-case when k='delete_account_payment' then 1 else 0 end
          and coalesce((select sum(amt) from funds),0)=coalesce((select sum(amt) from split),0),
          coalesce((select jsonb_agg(jsonb_build_object('kind','void','id',gen_random_uuid(),'target',uid,
            'staff',p_staff,'note','Direct payment reallocated','reallocation',p_entry->>'id')) from shares where receipt is not null),'[]'::jsonb)
          || coalesce((select jsonb_agg(jsonb_build_object('kind','payment','id',gen_random_uuid(),'accountPayment',uid,
            'bill',bill_id,'amount',amt,'date',data->>'date','method',data->>'method','note',data->>'note','staff',p_staff)
            order by data->>'date',seq,bill_end) from split),'[]'::jsonb)
        into target_found,split_valid,allocations;
        if not target_found or not split_valid then
          return jsonb_build_object('error','Payment unavailable or amount exceeds eligible bills on the selected date.');
        end if;
      end if;

      -- Compute the complete split before writing anything, under the same ledger lock.
      if k='account_payment' then
        if coalesce(p_entry->>'method','') not in ('Cash','UPI','Bank transfer','Cheque')
           or jsonb_typeof(p_entry->'vendor') is distinct from 'string' then
          return jsonb_build_object('error','Choose a supplier and payment method.');
        end if;
        remaining := (p_entry->>'amount')::bigint;
        for outstanding in
          with active_entries as (
            select c.* from public.supplier_current_entries c
            where not exists (select from public.supplier_events v
              where v.payload->>'kind'='void' and v.payload->>'target'=c.logical_id)
          ), applied as (
            select payload->>'bill' as bill_id, sum((payload->>'amount')::bigint) as total
            from active_entries where payload->>'kind'='payment' group by 1
          )
          select b.logical_id as bill_id, (b.payload->>'amount')::bigint - coalesce(a.total,0) as due
          from active_entries b
          join public.supplier_events original on original.payload->>'id'=b.logical_id
          left join applied a on a.bill_id=b.logical_id
          where b.payload->>'kind'='bill' and b.payload->'vendor'=p_entry->'vendor'
            and (b.payload->>'date')::date<=v_bill_date
          order by b.payload->>'date',original.seq
        loop
          continue when outstanding.due<=0;
          portion := least(remaining,outstanding.due);
          allocations := allocations || jsonb_build_array(jsonb_build_object(
            'kind','payment','id',gen_random_uuid(),'bill',outstanding.bill_id,
            'amount',portion,'method',p_entry->>'method','date',p_entry->>'date',
            'accountPayment',p_entry->>'id','note',p_entry->>'note','staff',p_staff));
          remaining := remaining - portion;
          exit when remaining=0;
        end loop;
        if remaining<>0 then
          return jsonb_build_object('error','Payment exceeds the balance eligible on this date.');
        end if;
      end if;

      if k = 'bill' then
        if edit_target is not null then
          select coalesce(sum((p.payload->>'amount')::bigint),0),min((p.payload->>'date')::date)
          into paid,v_due_date from public.supplier_current_entries p
          where p.payload->>'kind'='payment' and p.payload->>'bill'=edit_target
            and not exists(select from public.supplier_events v where v.payload->>'kind'='void' and v.payload->>'target'=p.logical_id);
          if paid>(p_entry->>'amount')::bigint or v_due_date<v_bill_date then
            return jsonb_build_object('error','Bill amount or date conflicts with existing payments.');
          end if;
        end if;
        if initial_payment is not null then
          if (initial_payment->>'amount')::bigint > (p_entry->>'amount')::bigint then
            return jsonb_build_object('error','Payment exceeds the bill total.');
          end if;
          if (initial_payment->>'id')::uuid = (p_entry->>'id')::uuid
             or exists(select from public.supplier_events where event_id=(initial_payment->>'id')::uuid) then
            return jsonb_build_object('error','Payment ID conflict.');
          end if;
        end if;
        if not exists (
          select from public.supplier_events
          where payload->>'kind' = 'vendor' and payload->'vendor' = p_entry->'vendor'
        ) then
          return jsonb_build_object('error', 'Supplier no longer exists. Refresh and try again.');
        end if;
        if p_entry->>'due' is not null then
          if jsonb_typeof(p_entry->'due') is distinct from 'string'
             or (p_entry->>'due') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
            return jsonb_build_object('error', 'Choose a valid due date.');
          end if;
          v_due_date := (p_entry->>'due')::date;
          if v_due_date < v_bill_date then
            return jsonb_build_object('error', 'Due date is before the bill date.');
          end if;
        end if;
        if exists (
          select from public.supplier_current_entries b
          where b.payload->>'kind' = 'bill' and b.logical_id is distinct from edit_target
            and b.payload->'vendor' = p_entry->'vendor'
            and lower(trim(b.payload->>'name')) = lower(new_name)
            and not exists (
              select from public.supplier_events v
              where v.payload->>'kind' = 'void' and v.payload->'target' = b.payload->'id'
            )
        ) then
          return jsonb_build_object('error', 'Bill number already used for this supplier.');
        end if;
      end if;

      if p_entry ? 'accountPayment' or p_entry ? 'reallocation' then
        return jsonb_build_object('error','Use the direct payment controls.');
      end if;
      if k='void' or edit_target is not null and k='payment' then
        if exists(select from public.supplier_events s where s.payload->>'kind'='payment' and s.payload ? 'accountPayment'
          and (s.payload->>'id'=p_entry->>'target' or (k='void' and s.payload->>'bill'=ref))
          and not exists(select from public.supplier_events v where v.payload->>'kind'='void' and v.payload->>'target'=s.payload->>'id')) then
          return jsonb_build_object('error','Edit or delete the direct payment in the supplier account first.');
        end if;
      end if;
      if k in ('payment','void') then
        select payload into parent from public.supplier_current_entries where logical_id = ref;
        if parent is null
           or parent->>'kind' not in ('bill','payment')
           or exists (
             select from public.supplier_events
             where payload->>'kind' = 'void' and (payload->>'target' = ref or (parent->>'kind'='payment' and payload->>'target'=parent->>'bill'))
           ) then
          return jsonb_build_object('error', 'Entry is missing or already cancelled.');
        end if;
        select coalesce(sum((p.payload->>'amount')::bigint), 0)
          into paid
          from public.supplier_current_entries p
          where p.payload->>'kind' = 'payment' and p.logical_id is distinct from edit_target
            and p.payload->>'bill' = ref
            and not exists (
              select from public.supplier_events v
              where v.payload->>'kind' = 'void' and v.payload->'target' = p.payload->'id'
            );

        if k = 'payment' then
          if parent->>'kind' <> 'bill' then
            return jsonb_build_object('error', 'Payments can only be applied to a bill.');
          end if;
          if (p_entry->>'date') < (parent->>'date') then
            return jsonb_build_object('error', 'Payment date is before the bill date.');
          end if;
          if paid + (p_entry->>'amount')::bigint > (parent->>'amount')::bigint then
            return jsonb_build_object('error', 'Payment exceeds the outstanding balance.');
          end if;
          if coalesce(p_entry->>'method', '') not in ('Cash','UPI','Bank transfer','Cheque') then
            return jsonb_build_object('error', 'Choose a valid payment method.');
          end if;
        end if;

        if k = 'void' then
          if paid > 0 and p_entry->'includePayments' is distinct from 'true'::jsonb then
            return jsonb_build_object('error', 'Reverse the payments first.');
          end if;
          if trim(p_entry->>'note') = '' then
            return jsonb_build_object('error', 'Enter a reason for this correction.');
          end if;
        end if;
      end if;

      insert into public.supplier_events(event_id, payload)
      values ((p_entry->>'id')::uuid, p_entry || jsonb_build_object('staff', p_staff));
      if k in ('account_payment','edit_account_payment','delete_account_payment') then
        insert into public.supplier_events(event_id,payload)
        select (part->>'id')::uuid,part from jsonb_array_elements(allocations) part;
      end if;
      if initial_payment is not null then
        insert into public.supplier_events(event_id,payload)
        values ((initial_payment->>'id')::uuid,jsonb_build_object(
          'kind','payment','id',initial_payment->>'id','bill',p_entry->>'id',
          'date',p_entry->>'date','amount',initial_payment->'amount',
          'method',initial_payment->>'method','staff',p_staff,'note','Paid with bill'));
      end if;
    end if;
  end if;

  select coalesce(jsonb_agg(payload order by seq), '[]'::jsonb)
    into history
    from public.supplier_events;

  return jsonb_build_object('entries', history);
end $$;

revoke all on function public.supplier_ledger(text, text, bigint, jsonb) from public;
grant execute on function public.supplier_ledger(text, text, bigint, jsonb) to anon, authenticated;

notify pgrst, 'reload schema';
commit;
