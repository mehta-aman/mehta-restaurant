-- Existing products remain priced per item. For weighed products price is INR per kg.
ALTER TABLE public.menu_items
  ADD COLUMN IF NOT EXISTS sold_by_weight boolean NOT NULL DEFAULT false;
