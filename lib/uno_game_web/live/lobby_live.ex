defmodule UnoGameWeb.LobbyLive do # solo mantiene comunicación con juego live
  use UnoGameWeb, :live_view

  @impl true
  def mount(params, _session, socket) do # envia el nombre de la sala y el modo
    sala_inicial = params["sala"] || generar_codigo_sala()
    modo_inicial = if params["modo"] == "no_mercy", do: "no_mercy", else: "normal"
    {:ok, assign(socket, nombre: "", sala: sala_inicial, modo: modo_inicial)}
  end

  @impl true
  def handle_event("validar", %{"nombre" => nombre, "sala" => sala} = params, socket) do
    modo = params["modo"] || socket.assigns.modo
    {:noreply, assign(socket, nombre: nombre, sala: sala, modo: modo)}
  end

  @impl true
  def handle_event("nueva_sala", _params, socket) do
    {:noreply, assign(socket, sala: generar_codigo_sala())}
  end

  @impl true
  def handle_event("entrar", %{"nombre" => nombre, "sala" => sala} = params, socket) do # envía el formulario
    nombre_limpio = String.trim(nombre) # limpia los datos
    sala_limpia = sala |> String.trim() |> String.downcase() # pasa minusculas
    modo = if params["modo"] == "no_mercy", do: "no_mercy", else: "normal"

    cond do
      nombre_limpio == "" ->
        {:noreply, put_flash(socket, :error, "Escribe tu nombre antes de entrar.")}

      sala_limpia == "" ->
        {:noreply, put_flash(socket, :error, "Escribe el código de la sala.")}

      true ->
        {:noreply,
         push_navigate(socket,
           to: ~p"/juego/#{sala_limpia}?#{[nombre: nombre_limpio, modo: modo]}"
         )} # manda los datos limpios a juego live
    end
  end

  defp generar_codigo_sala do
    "sala-#{:rand.uniform(900) + 100}"
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="relative min-h-dvh overflow-hidden bg-emerald-900 flex items-center justify-center px-4 py-8 sm:p-6">
      <%!-- Cartas decorativas de fondo --%>
      <div aria-hidden="true" class="pointer-events-none absolute inset-0">
        <div class="absolute -top-10 -left-8 h-48 w-32 -rotate-12 rounded-2xl bg-red-700 sm:h-64 sm:w-44">
        </div>
        <div class="absolute top-24 -right-10 h-44 w-28 rotate-12 rounded-2xl bg-amber-500 sm:h-60 sm:w-40">
        </div>
        <div class="absolute -bottom-12 -left-6 h-44 w-28 rotate-6 rounded-2xl bg-sky-700 sm:h-60 sm:w-40">
        </div>
        <div class="absolute -bottom-8 -right-8 h-48 w-32 -rotate-6 rounded-2xl bg-teal-700 sm:h-64 sm:w-44">
        </div>
        <div class="absolute inset-0 bg-emerald-950/70"></div>
      </div>

      <main class="relative w-full max-w-sm sm:max-w-md">
        <%!-- Logo --%>
        <div class="flex justify-center -mb-8 relative z-10">
          <div class="-rotate-6 rounded-[50%] bg-rose-600 px-6 py-3 shadow-4xl">
            <span class="block text-5xl sm:text-5xl font-black italic tracking-tight text-yellow-300 [text-shadow:4px_4px_0_#000]">
              UNO
            </span>
          </div>
        </div>

        <div class="rounded-3xl bg-emerald-400/10 p-6 pt-12 ring-1 ring-white/10 backdrop-blur sm:p-8 sm:pt-14">
          <header class="mb-6 text-center">
            <h1 class="text-xl font-bold sm:text-2xl">Arma tu mesa</h1>
            <p class="mt-1.5 text-sm text-stone-400">
              Escribe tu nombre y pásale el código de sala a tus amigos.
            </p>
            <div class="mt-3 flex items-center justify-center gap-1.5 text-xs text-stone-200">
              <span class="ml-1">de 2 a 10 jugadores</span>
            </div>
          </header>

          <form phx-change="validar" phx-submit="entrar" class="space-y-5">
            <div>
              <label for="nombre" class="mb-1.5 block text-xs font-semibold uppercase tracking-widest text-stone-200">
                Tu nombre
              </label>
              <input
                id="nombre"
                type="text"
                name="nombre"
                value={@nombre}
                placeholder="Ana"
                maxlength="16"
                autofocus
                autocomplete="nickname"
                class="w-full rounded-xl border-0 bg-emerald-800 px-4 py-3 text-base text-white placeholder-stone-400 ring-1 ring-stone-200 transition focus:outline-none focus:ring-2 focus:ring-stone-400"
              />
            </div>

            <div>
              <span class="mb-1.5 block text-xs font-semibold uppercase tracking-widest text-stone-200">
                Modo de juego
              </span>
              <div class="grid grid-cols-2 gap-2">
                <label class={[
                  "flex flex-col rounded-xl p-3 cursor-pointer transition",
                  if(@modo == "normal",
                    do: "bg-emerald-700 ring-2 ring-yellow-400 text-white",
                    else: "bg-emerald-800/70 ring-1 ring-stone-200/40 text-stone-300 hover:bg-emerald-800"
                  )
                ]}>
                  <input type="radio" name="modo" value="normal" checked={@modo == "normal"} class="sr-only" />
                  <span class="text-sm font-extrabold">Clásico</span>
                  <span class="mt-0.5 text-[11px] text-stone-300">108 cartas · +2 y +4</span>
                </label>

                <label class={[
                  "flex flex-col rounded-xl p-3 cursor-pointer transition",
                  if(@modo == "no_mercy",
                    do: "bg-rose-900/90 ring-2 ring-rose-400 text-white",
                    else: "bg-emerald-800/70 ring-1 ring-stone-200/40 text-stone-300 hover:bg-emerald-800"
                  )
                ]}>
                  <input type="radio" name="modo" value="no_mercy" checked={@modo == "no_mercy"} class="sr-only" />
                  <span class="text-sm font-extrabold text-rose-200">No Mercy</span>
                  <span class="mt-0.5 text-[11px] text-rose-200/80">+6, +10, 7 cambia, 0 rota</span>
                </label>
              </div>
            </div>

            <div>
              <label for="sala" class="mb-1.5 block text-xs font-semibold uppercase tracking-widest text-stone-200">
                Código de sala
              </label>
              <div class="flex gap-2">
                <input
                  id="sala"
                  type="text"
                  name="sala"
                  value={@sala}
                  placeholder="sala-101"
                  maxlength="20"
                  autocomplete="off"
                  autocapitalize="off"
                  spellcheck="false"
                  class="min-w-0 flex-1 rounded-xl border-0 bg-emerald-800 px-4 py-3 font-mono text-base text-white placeholder-stone-400 ring-1 ring-stone-200 transition focus:outline-none focus:ring-2 focus:ring-stone-400"
                />
                <button
                  type="button"
                  phx-click="nueva_sala"
                  aria-label="Generar código aleatorio"
                  title="Generar código aleatorio"
                  class="flex w-12 shrink-0 items-center justify-center rounded-xl bg-emerald-800 text-stone-300 ring-1 ring-stone-200 transition hover:bg-emerald-700 hover:text-white active:scale-95"
                >
                  <.icon name="hero-arrow-path" class="h-5 w-5" />
                </button>
              </div>
            </div>

            <button
              type="submit"
              class="w-full rounded-xl bg-yellow-400 py-3.5 text-base font-extrabold text-zinc-900 shadow-[0_4px_0_0_#a16207] transition hover:bg-yellow-300 active:translate-y-1 active:shadow-none"
            >
              Entrar a la mesa
            </button>
          </form>
        </div>
      </main>
    </div>
    """
  end
end
