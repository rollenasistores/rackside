# The Rackside account API (Laravel), served by FrankenPHP.
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-interaction --no-scripts --prefer-dist --optimize-autoloader --ignore-platform-reqs

FROM dunglas/frankenphp:1-php8.4
RUN install-php-extensions pdo_sqlite pdo_mysql pdo_pgsql opcache
WORKDIR /app
COPY . .
COPY --from=vendor /app/vendor ./vendor
RUN rm -f .env bootstrap/cache/*.php \
    && php artisan package:discover --ansi \
    && mkdir -p /data && chown -R www-data:www-data /data storage bootstrap/cache
ENV APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr \
    DB_CONNECTION=sqlite \
    DB_DATABASE=/data/database.sqlite \
    SESSION_DRIVER=array \
    CACHE_STORE=file \
    QUEUE_CONNECTION=sync
USER www-data
EXPOSE 8080
# The database file lives on a volume, so it is created and migrated when the container starts.
CMD ["sh", "-c", "touch /data/database.sqlite && php artisan migrate --force && php artisan config:cache && php artisan route:cache && exec frankenphp php-server --root public --listen :8080"]
