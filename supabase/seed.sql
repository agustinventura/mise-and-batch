-- =============================================================================
-- Mise and Batch — Seed determinista local y CI (ADR-008, tech-spec §4.2)
-- =============================================================================

-- Hogar principal local
INSERT INTO public.households (id, name)
VALUES ('11111111-1111-4111-8111-111111111111', 'Casa Local')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.members (id, household_id, display_name)
VALUES
  ('22222222-2222-4222-8222-222222222221', '11111111-1111-4111-8111-111111111111', 'Agustín'),
  ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 'María')
ON CONFLICT (id) DO NOTHING;

-- Cuenta técnica local del hogar principal
INSERT INTO auth.users (
  instance_id,
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  confirmation_token,
  recovery_token,
  email_change_token_new,
  email_change,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000000000',
  '33333333-3333-4333-8333-333333333331',
  'authenticated',
  'authenticated',
  'dogfood-local@miseandbatch.local',
  crypt('local-dogfood-pass-2026', gen_salt('bf')),
  now(),
  '',
  '',
  '',
  '',
  '{"provider":"email","providers":["email"],"household_id":"11111111-1111-4111-8111-111111111111"}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.identities (
  id,
  user_id,
  provider_id,
  identity_data,
  provider,
  last_sign_in_at,
  created_at,
  updated_at
)
VALUES (
  '33333333-3333-4333-8333-333333333332',
  '33333333-3333-4333-8333-333333333331',
  '33333333-3333-4333-8333-333333333331',
  '{"sub":"33333333-3333-4333-8333-333333333331","email":"dogfood-local@miseandbatch.local","email_verified":true}'::jsonb,
  'email',
  now(),
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;

-- Hogar secundario para pruebas de aislamiento RLS
INSERT INTO public.households (id, name)
VALUES ('99999999-9999-4999-8999-999999999999', 'Casa Ajena RLS')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.members (id, household_id, display_name)
VALUES (
  '99999999-9999-4999-8999-999999999991',
  '99999999-9999-4999-8999-999999999999',
  'Otro Miembro'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (
  instance_id,
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  confirmation_token,
  recovery_token,
  email_change_token_new,
  email_change,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at
)
VALUES (
  '00000000-0000-0000-0000-000000000000',
  '99999999-9999-4999-8999-999999999992',
  'authenticated',
  'authenticated',
  'rls-other@miseandbatch.local',
  crypt('local-rls-other-pass-2026', gen_salt('bf')),
  now(),
  '',
  '',
  '',
  '',
  '{"provider":"email","providers":["email"],"household_id":"99999999-9999-4999-8999-999999999999"}'::jsonb,
  '{}'::jsonb,
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.identities (
  id,
  user_id,
  provider_id,
  identity_data,
  provider,
  last_sign_in_at,
  created_at,
  updated_at
)
VALUES (
  '99999999-9999-4999-8999-999999999993',
  '99999999-9999-4999-8999-999999999992',
  '99999999-9999-4999-8999-999999999992',
  '{"sub":"99999999-9999-4999-8999-999999999992","email":"rls-other@miseandbatch.local","email_verified":true}'::jsonb,
  'email',
  now(),
  now(),
  now()
)
ON CONFLICT (id) DO NOTHING;
