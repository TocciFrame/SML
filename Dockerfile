# ---- build: generate the Tailwind CSS, then publish the app ----
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY . .
# wwwroot/css/tailwind.css is not in git, so it must be generated before publishing
RUN curl -sSL -o /usr/local/bin/tailwindcss https://github.com/tailwindlabs/tailwindcss/releases/latest/download/tailwindcss-linux-x64 \
 && chmod +x /usr/local/bin/tailwindcss \
 && tailwindcss -i Styles/app.css -o wwwroot/css/tailwind.css --minify
RUN dotnet publish SML.csproj -c Release -o /app

# ---- run ----
FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
# the host's proxy handles HTTPS; trust its forwarded headers
ENV ASPNETCORE_FORWARDEDHEADERS_ENABLED=true
EXPOSE 8080
# listen on the port the host gives us (PORT), or 8080
CMD ["sh", "-c", "ASPNETCORE_URLS=http://0.0.0.0:${PORT:-8080} dotnet SML.dll"]