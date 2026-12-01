-- Stage 6: material used on site (entered in the DPR) is a stock movement of its own kind.
alter type public.stock_move_kind add value if not exists 'consumption';
