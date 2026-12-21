-- Home banners: the admin chooses which slider each banner shows in.
-- top = the slider at the top of the customer home, bottom = the one under the suggested stores.
alter table public.home_banners
  add column if not exists placement text not null default 'top';

do $$ begin
  alter table public.home_banners
    add constraint home_banners_placement_check check (placement in ('top', 'bottom'));
exception when duplicate_object then null;
end $$;
