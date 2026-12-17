const $ = (id) => document.getElementById(id);

// Modal list menu used by every shop/property. items: { name, info, price, label, disabled, action }.
export class ShopUI {
  constructor() {
    this.el = $('shop');
    this.open = false;
    $('shopClose').addEventListener('click', () => this.close());
  }
  show(title, sub, items, onClose) {
    this.onClose = onClose;
    $('shopTitle').textContent = title;
    $('shopSub').textContent = sub || '';
    const list = $('shopList');
    list.innerHTML = '';
    for (const it of items) {
      const row = document.createElement('div');
      row.className = 'shopItem';
      row.innerHTML = `<div class="nm"><b></b><span></span></div><div class="pr"></div><button></button>`;
      row.querySelector('b').textContent = it.name;
      row.querySelector('span').textContent = it.info || '';
      row.querySelector('.pr').textContent = it.price != null ? '$' + it.price.toLocaleString('ru-RU') : '';
      const b = row.querySelector('button');
      b.textContent = it.label || 'Купить';
      b.disabled = !!it.disabled;
      b.addEventListener('click', () => { it.action(); });
      list.appendChild(row);
    }
    this.el.classList.remove('hidden');
    $('toast').classList.add('hidden');
    this.open = true;
  }
  close() {
    if (!this.open) return;
    this.el.classList.add('hidden');
    this.open = false;
    (this.onClose || this.onCloseDefault)?.();
  }
}
