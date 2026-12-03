-- Logical V019: updated_at and audit triggers

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DO $$ DECLARE t TEXT;
BEGIN
  FOR t IN SELECT unnest(ARRAY[
    'regions','facilities','users','equipment_categories','equipment','distributions',
    'functional_tests','trainings','handovers','fault_tickets','downtime_records','maintenance_schedules'
  ]) LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_updated_at ON %I; CREATE TRIGGER trg_updated_at BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();', t, t);
  END LOOP;
END $$;

CREATE OR REPLACE FUNCTION public.write_audit_log()
RETURNS TRIGGER AS $$
DECLARE
  v_user_id UUID;
  v_actor_type actor_type;
BEGIN
  SELECT id INTO v_user_id FROM public.users WHERE auth_user_id = auth.uid() LIMIT 1;
  v_actor_type := CASE WHEN v_user_id IS NULL THEN 'SYSTEM'::actor_type ELSE 'USER'::actor_type END;
  INSERT INTO public.audit_log(user_id, actor_type, action, table_name, record_id, before_data, after_data)
  VALUES (
    v_user_id,
    v_actor_type,
    CASE TG_OP WHEN 'INSERT' THEN 'CREATE' ELSE TG_OP END,
    TG_TABLE_NAME,
    COALESCE(NEW.id, OLD.id),
    CASE WHEN TG_OP != 'INSERT' THEN to_jsonb(OLD) END,
    CASE WHEN TG_OP != 'DELETE' THEN to_jsonb(NEW) END
  );
  RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DO $$ DECLARE t TEXT;
BEGIN
  FOR t IN SELECT unnest(ARRAY[
    'equipment','fault_tickets','distributions','handovers','maintenance_schedules','file_attachments'
  ]) LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_audit ON %I; CREATE TRIGGER trg_audit AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();', t, t);
  END LOOP;
END $$;
