FROM scratch

COPY --exclude=src/drop.* src/ /app/
COPY assets/[ab].txt /assets/
ONBUILD COPY trigger.txt /trigger
COPY --from=stage stage.txt /stage
ADD https://example.com/remote /remote
COPY ../outside.txt /bad
