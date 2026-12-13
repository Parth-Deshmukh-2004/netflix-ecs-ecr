// To use real posters, add an `img` URL to any title (e.g. from TMDB or your own /images folder).
const hues = [350, 210, 270, 30, 160, 0, 190, 320];
const mk = (title, year, genre, desc, extra = {}) => ({ title, year, genre, desc, ...extra });

const rows = [
  { name: "Trending Now", items: [
    mk("Midnight Harbor", 2025, "Thriller", "A night-shift dockworker finds a ledger that names everyone in town."),
    mk("Neon Orbit", 2024, "Sci-Fi", "A salvage crew drifts into a signal that predates humanity."),
    mk("The Last Bakery", 2023, "Drama", "Three generations fight to keep one oven burning."),
    mk("Paper Kingdoms", 2025, "Fantasy", "A cartographer redraws the map and the world follows."),
    mk("Static", 2022, "Mystery", "A radio host hears her own voice, one day early."),
    mk("Run Cold", 2024, "Action", "A courier has six hours to cross a frozen city."),
    mk("Saffron Road", 2023, "Comedy", "A family road trip with one rented van and too many opinions.")
  ]},
  { name: "Top Picks for You", tall: true, items: [
    mk("Echo Valley", 2025, "Drama", "Two sisters inherit a farm and a decades-old secret."),
    mk("Glass Tide", 2024, "Thriller", "A marine biologist uncovers what the sea has been hiding."),
    mk("Crown of Ash", 2023, "Fantasy", "A deposed heir rebuilds an army from the ruins."),
    mk("Pocket Universe", 2025, "Sci-Fi", "A physics student opens a door in her dorm room."),
    mk("Blue Hour", 2022, "Romance", "Two strangers share the same train every dawn."),
    mk("Iron Lantern", 2024, "Action", "A retired guard returns for one final shift."),
    mk("Quiet Fire", 2023, "Drama", "A wildfire crew faces its hardest season.")
  ]},
  { name: "Binge-Worthy Series", items: [
    mk("Dead Reckoning", 2025, "Series", "Eight episodes. One missing ship. Nobody tells the truth."),
    mk("Campus Zero", 2024, "Series", "A university town where every experiment goes live."),
    mk("The Long Table", 2023, "Series", "A chef, a feud, and a restaurant that will not close."),
    mk("Signal Fires", 2025, "Series", "Mountain villages race to warn each other of the storm."),
    mk("Kite Season", 2022, "Series", "A summer in a seaside town changes four friends for good."),
    mk("Black Orchard", 2024, "Series", "A detective returns to the town she swore to leave.")
  ]},
  { name: "Watch It Again", items: [
    mk("Moon Over Mumbai", 2021, "Romance", "A rain-soaked love story across one monsoon."),
    mk("Afterglow", 2020, "Drama", "A musician rebuilds after the final tour."),
    mk("Hollow Peak", 2022, "Horror", "A hiking trip goes quiet in all the wrong ways."),
    mk("Tin Soldiers", 2021, "War", "Five letters. One unit. A long way home."),
    mk("Sunday Rules", 2023, "Comedy", "Every family dinner ends in a new tradition."),
    mk("Deep Field", 2024, "Sci-Fi", "An observatory catches something looking back.")
  ]}
];

const all = rows.flatMap(r => r.items);
const list = new Set();
let n = 0;
const bg = (t, i) => t.img
  ? `url(${t.img})`
  : `linear-gradient(135deg,hsl(${hues[i % hues.length]} 70% 38%),hsl(${(hues[i % hues.length] + 40) % 360} 60% 14%))`;

all.forEach((t, i) => (t.bg = bg(t, i)));

const rowsEl = document.getElementById("rows");
function render(filter = "") {
  rowsEl.innerHTML = "";
  rows.forEach(r => {
    const items = r.items.filter(t => t.title.toLowerCase().includes(filter));
    if (!items.length) return;
    const sec = document.createElement("section");
    sec.className = "row";
    sec.innerHTML = `<h2>${r.name}</h2><div class="track"></div>`;
    const track = sec.querySelector(".track");
    items.forEach(t => {
      const b = document.createElement("button");
      b.className = "card" + (r.tall ? " tall" : "");
      b.style.backgroundImage = t.bg;
      b.textContent = t.title;
      b.onclick = () => openModal(t);
      track.appendChild(b);
    });
    rowsEl.appendChild(sec);
  });
  if (!rowsEl.children.length) rowsEl.innerHTML = '<p style="padding:120px 4%">No titles match your search. Try a different word.</p>';
}

// Hero
let feature = all[0];
function setHero(t) {
  feature = t;
  document.getElementById("hero-title").textContent = t.title;
  document.getElementById("hero-desc").textContent = t.desc;
  document.getElementById("hero").style.setProperty("--hero-bg", t.bg);
}
setHero(all[0]);
setInterval(() => { if (document.getElementById("modal").hidden) setHero(all[++n % 7]); }, 9000);

// Modal
const modal = document.getElementById("modal");
let current;
function openModal(t) {
  current = t;
  document.getElementById("modal-art").style.background = t.bg;
  document.getElementById("modal-art").style.backgroundSize = "cover";
  document.getElementById("m-title").textContent = t.title;
  document.getElementById("m-meta").textContent = `${t.year}  |  ${t.genre}`;
  document.getElementById("m-desc").textContent = t.desc;
  document.getElementById("m-list").textContent = list.has(t.title) ? "\u2713 In My List" : "+ My List";
  modal.hidden = false;
  document.getElementById("close").focus();
}
const closeModal = () => (modal.hidden = true);
document.getElementById("close").onclick = closeModal;
modal.onclick = e => { if (e.target === modal) closeModal(); };
document.addEventListener("keydown", e => { if (e.key === "Escape") closeModal(); });
document.getElementById("m-list").onclick = e => {
  list.has(current.title) ? list.delete(current.title) : list.add(current.title);
  e.target.textContent = list.has(current.title) ? "\u2713 In My List" : "+ My List";
};
document.getElementById("hero-more").onclick = () => openModal(feature);
document.getElementById("hero-play").onclick = () => openModal(feature);

// Search + nav
document.getElementById("search").addEventListener("input", e => render(e.target.value.trim().toLowerCase()));
window.addEventListener("scroll", () => document.getElementById("nav").classList.toggle("solid", scrollY > 40));

render();
