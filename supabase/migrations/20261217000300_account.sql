create function public.delete_account()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  delete from auth.users where id = actor;
  return '{"ok":true}'::jsonb;
end;
$$;

revoke execute on function public.delete_account() from public, anon, authenticated;
grant execute on function public.delete_account() to authenticated;
