declare namespace App {
  interface Locals {
    menuAccess?: Promise<NonNullable<Locals['navigation']>['access']>;
    navigation?: { access: {stock:boolean;finance:boolean;warranty:boolean;reports:boolean}|null; customers:boolean; orders:boolean };
    staffUserId?: string;
    staff?: import('./lib/server/staff').StaffMember;
    staffClient?: import('./lib/server/staff').StaffClient;
  }
}
