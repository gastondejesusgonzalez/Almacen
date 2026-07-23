import { useState } from 'react';
import { useAlmacen } from '../../../context/AlmacenContext';
import { colors, tabStyle } from '../../../styles/tokens';
import Productos from './Productos';
import Proveedores from './Proveedores';
import Usuarios from './Usuarios';
import CategoriasUnidades from './CategoriasUnidades';
import CatalogoLog from './CatalogoLog';

export default function Catalogos() {
  const { currentUser } = useAlmacen();
  const [catTab, setCatTab] = useState('productos');
  const [searchCat, setSearchCat] = useState('');

  const canEditCatalog = currentUser.rol === 'Almacenista' || currentUser.rol === 'Administrador';
  const isAdmin = currentUser.rol === 'Administrador';

  const tab = (key, label) => (
    <button key={key} onClick={() => setCatTab(key)} style={tabStyle(catTab === key)}>
      {label}
    </button>
  );

  return (
    <div>
      <div style={{ marginBottom: 20 }}>
        <div style={{ fontSize: 22, fontWeight: 700 }}>Catálogos</div>
        <div style={{ fontSize: 14, color: colors.textMuted, marginTop: 2 }}>Productos, usuarios y proveedores del sistema</div>
      </div>
      <div style={{ display: 'flex', gap: 8, marginBottom: 16, flexWrap: 'wrap' }}>
        {tab('productos', 'Productos')}
        {canEditCatalog && tab('categorias', 'Categorías')}
        {canEditCatalog && tab('unidades', 'Unidades')}
        {isAdmin && tab('usuarios', 'Usuarios')}
        {tab('proveedores', 'Proveedores')}
        {canEditCatalog && tab('historial', 'Historial')}
        <input
          value={searchCat}
          onChange={(e) => setSearchCat(e.target.value)}
          placeholder="Buscar..."
          style={{ marginLeft: 'auto', padding: '10px 14px', borderRadius: 10, border: `1px solid ${colors.borderInput}`, fontSize: 13.5, minWidth: 220, boxSizing: 'border-box', outline: 'none' }}
        />
      </div>

      {catTab === 'productos' && <Productos search={searchCat} canEdit={canEditCatalog} />}
      {catTab === 'usuarios' && isAdmin && <Usuarios search={searchCat} />}
      {catTab === 'proveedores' && <Proveedores search={searchCat} canEdit={canEditCatalog} />}
      {catTab === 'categorias' && canEditCatalog && <CategoriasUnidades kind="categorias" />}
      {catTab === 'unidades' && canEditCatalog && <CategoriasUnidades kind="unidades" />}
      {catTab === 'historial' && canEditCatalog && <CatalogoLog />}
    </div>
  );
}
