ALTER POLICY content_models_read ON public.content_models TO authenticated USING (is_active);

-- Regression checks exercise real row-level access without modifying any records.
DO $test$
DECLARE
  expected_active bigint;
  expected_all bigint;
  visible_count bigint;
  hidden_count bigint;
  admin_user uuid;
BEGIN
  SELECT count(*), count(*) FILTER (WHERE is_active) INTO expected_all, expected_active FROM public.content_models;
  SELECT user_id INTO admin_user FROM public.platform_admins ORDER BY user_id LIMIT 1;
  IF admin_user IS NULL THEN
    RAISE EXCEPTION 'A platform administrator is required to verify catalogue management access';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000019', true);
  PERFORM set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000019","role":"authenticated"}', true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*), count(*) FILTER (WHERE NOT is_active) INTO visible_count, hidden_count FROM public.content_models;
  IF visible_count <> expected_active OR hidden_count <> 0 THEN
    RAISE EXCEPTION 'Regular users must see only active content models';
  END IF;
  EXECUTE 'RESET ROLE';

  PERFORM set_config('request.jwt.claim.sub', admin_user::text, true);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', admin_user, 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO visible_count FROM public.content_models;
  IF visible_count <> expected_all THEN
    RAISE EXCEPTION 'Platform administrators must retain access to all content models';
  END IF;
  EXECUTE 'RESET ROLE';
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM set_config('request.jwt.claims', '{}', true);
END
$test$;