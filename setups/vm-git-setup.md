# Setup sync between host and virtual machine

## Virtual Machine: Create bare repository in virtual machine

```sh
# target directory for storing bare repositories: /home/<USER_NAME>/repositories
# this will contain the directories for each repository
cd <USER_HOME>
mkdir -p <USER_HOME>/repositories
cd repositories
mkdir -p <REPO_NAME>
cd <REPO_NAME>
git init --bare
```

## Host: Add bare repository from virtual machine as a remote

```sh
# add remote `vm`
git remote add vm <USER_NAME>@<IP_ADDR>:/home/<USER_NAME>/repositories/<REPO_NAME>
# for ssh with custom port
# git remote add vm ssh://<USER_NAME>@<IP_ADDR>:<SSH_CUSTOM_PORT>/home/<USER_NAME>/repositories/<REPO_NAME>

# check remote list
git remote -v

# push changes to vm
git push vm
```

## Virtual Machine: Clone from the bare repository

```sh
cd <USER_HOME>
mkdir -p workspace
cd workspace
mkdir -p <REPO_NAME>
cd <REPO_NAME>
git clone /home/<USER_NAME>/repositories/<REPO_NAME>
cd <REPO_NAME>

# set user name and email for commit
git config user.name "user name"
git config user.email "user@email.com"

# make the changes and commit
# git commit -m "commit message"
git push
```

## Host: Pull commits from virtual machine

```sh
# fetch changes from vm
git fetch vm

# rebase from vm
git rebase vm

# pull from vm
# git pull vm

# push to origin
git push
```
