-- Pin the search path for pure SQL helpers. Their implementations use
-- only built-in functions/operators and do not resolve application objects.
ALTER FUNCTION public.storage_bucket_type_ok(text, text) SET search_path = '';
ALTER FUNCTION public.storage_entity_id(text) SET search_path = '';
ALTER FUNCTION public.storage_entity_type(text) SET search_path = '';
