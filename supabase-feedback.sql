-- Сообщения в поддержку из игры «Столетия».
-- Запускается один раз: Supabase → SQL Editor → вставить этот текст → Run.
-- Читать сообщения: Supabase → Table Editor → game_feedback.
--
-- С сайта можно только ДОБАВЛЯТЬ сообщения. Читать, менять и удалять их
-- с сайта нельзя: их видит только владелец базы в панели Supabase.

create table if not exists public.game_feedback (
    id uuid primary key default gen_random_uuid(),
    game text not null default 'stoletiya' check (char_length(game) between 1 and 30),
    name text check (name is null or char_length(name) <= 40),
    message text not null check (char_length(message) between 3 and 1000),
    created_at timestamptz not null default now()
);

alter table public.game_feedback enable row level security;

revoke all on public.game_feedback from anon, authenticated;
grant insert (game, name, message) on public.game_feedback to anon, authenticated;

drop policy if exists "game_feedback_add" on public.game_feedback;
create policy "game_feedback_add" on public.game_feedback
    for insert to anon, authenticated with check (true);
