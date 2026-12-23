web: bundle exec puma -C config/puma.rb
release: env DATABASE_PRIVATE_URL= bundle exec rake db:ensure_seeded db:migrate
