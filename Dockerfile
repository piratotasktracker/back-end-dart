FROM dart:stable AS build

WORKDIR /app
COPY pubspec.* ./
RUN dart pub get

# envied compiles configuration into the binary, so `.env` must be in the
# build context. It stays in the build stage only.
COPY . .
RUN dart run build_runner build --delete-conflicting-outputs \
 && dart compile exe bin/server.dart -o bin/server

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/bin/server /app/bin/
COPY swagger.yaml /app/swagger.yaml

WORKDIR /app
EXPOSE 8081
CMD ["/app/bin/server"]
