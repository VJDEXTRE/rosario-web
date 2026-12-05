export const grupos = ['Gloriosos', 'Gozosos', 'Dolorosos', 'Luminosos'];
const semana = [0, 1, 2, 0, 3, 2, 1];

export function misterioDelDia(fecha = new Date()) {
    return grupos[semana[fecha.getDay()]];
}
