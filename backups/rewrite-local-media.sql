DO $$
DECLARE
  col record;
  old_prefix text := 'https?://((149[.]56[.]240[.]225:4118|sit[.]edu[.]la)/uploads/|localhost:8333/university-media/)';
  local_prefix text := 'http://localhost:5000/uploads/';
BEGIN
  IF current_database() <> 'sit_local' OR current_user <> 'sit_local' THEN
    RAISE EXCEPTION 'Run this on the local sit_local database only';
  END IF;

  FOR col IN
    SELECT table_name, column_name, udt_name
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND udt_name IN ('text', 'varchar', '_text', '_varchar')
  LOOP
    IF col.udt_name IN ('_text', '_varchar') THEN
      EXECUTE format(
        'UPDATE public.%1$I SET %2$I = ARRAY(
           SELECT regexp_replace(element, $1, $2, ''g'')
           FROM unnest(%2$I) WITH ORDINALITY AS arr(element, ord)
           ORDER BY ord
         ) WHERE %2$I::text ~ $1', col.table_name, col.column_name
      ) USING old_prefix, local_prefix;
    ELSE
      EXECUTE format(
        'UPDATE public.%1$I SET %2$I = regexp_replace(%2$I, $1, $2, ''g'')
         WHERE %2$I ~ $1', col.table_name, col.column_name
      ) USING old_prefix, local_prefix;
    END IF;
  END LOOP;
END $$;
